//! Shared types for the vanity key search backends.

use serde::Serialize;

/// Maximum prefix length in hex characters. 16 nibbles = 8 bytes = the widest
/// prefix the GPU shader compares (compressed-key bytes 0..8).
pub const MAX_NIBBLES: usize = 16;

/// A parsed, validated hex prefix (1..=16 nibbles).
#[derive(Clone, Copy, Debug)]
pub struct Prefix {
    /// Packed prefix bytes, high nibble first ("F8A" -> [0xF8, 0xA0, 0, ...]).
    pub bytes: [u8; 8],
    pub nibbles: u32,
}

impl Prefix {
    pub fn parse(s: &str) -> Result<Self, String> {
        let s = s.trim().to_uppercase();
        if s.is_empty() || s.len() > MAX_NIBBLES {
            return Err(format!("Prefix must be 1-{MAX_NIBBLES} hex characters"));
        }
        if !s.chars().all(|c| c.is_ascii_hexdigit()) {
            return Err("Prefix must contain only hex characters (0-9, A-F)".into());
        }
        if s.starts_with("00") || s.starts_with("FF") {
            return Err("Prefixes starting with 00 or FF are reserved by MeshCore".into());
        }
        let mut bytes = [0u8; 8];
        for (i, c) in s.chars().enumerate() {
            let nibble = c.to_digit(16).unwrap() as u8;
            if i % 2 == 0 {
                bytes[i / 2] = nibble << 4;
            } else {
                bytes[i / 2] |= nibble;
            }
        }
        Ok(Prefix {
            bytes,
            nibbles: s.len() as u32,
        })
    }

    pub fn matches(&self, pubkey: &[u8; 32]) -> bool {
        let full_bytes = (self.nibbles / 2) as usize;
        if pubkey[..full_bytes] != self.bytes[..full_bytes] {
            return false;
        }
        if self.nibbles % 2 == 1 && (pubkey[full_bytes] & 0xF0) != (self.bytes[full_bytes] & 0xF0)
        {
            return false;
        }
        true
    }

    /// First 8 prefix bytes and a mask, packed big-endian-first, for the GPU's
    /// 64-bit compare of compressed-key bytes 0..8.
    pub fn as_u64_and_mask(&self) -> (u64, u64) {
        let value = u64::from_be_bytes(self.bytes);
        let mask = if self.nibbles >= 16 {
            u64::MAX
        } else {
            u64::MAX << (64 - 4 * self.nibbles)
        };
        (value & mask, mask)
    }
}

/// A found key pair, in MeshCore's format:
/// private key = clamped scalar (32) || nonce half (32).
#[derive(Clone, Debug, Serialize)]
pub struct FoundKey {
    #[serde(rename = "publicKey")]
    pub public_key: String,
    #[serde(rename = "privateKey")]
    pub private_key: String,
}

impl FoundKey {
    pub fn new(pubkey: &[u8; 32], scalar: &[u8; 32], nonce_half: &[u8; 32]) -> Self {
        let mut private = [0u8; 64];
        private[..32].copy_from_slice(scalar);
        private[32..].copy_from_slice(nonce_half);
        FoundKey {
            public_key: hex::encode_upper(pubkey),
            private_key: hex::encode_upper(private),
        }
    }
}

/// RFC 8032 scalar clamping.
pub fn clamp(scalar: &mut [u8; 32]) {
    scalar[0] &= 248;
    scalar[31] &= 63;
    scalar[31] |= 64;
}

/// True if the scalar satisfies the clamp-bit invariants MeshCore checks.
pub fn is_clamped(scalar: &[u8; 32]) -> bool {
    scalar[0] & 7 == 0 && scalar[31] & 192 == 64
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pubkey(prefix_hex: &str) -> [u8; 32] {
        let mut k = [0u8; 32];
        let bytes = hex::decode(prefix_hex).unwrap();
        k[..bytes.len()].copy_from_slice(&bytes);
        k
    }

    #[test]
    fn parses_up_to_16_nibbles() {
        assert!(Prefix::parse("").is_err());
        assert!(Prefix::parse("12345678ABCDEF012").is_err()); // 17 chars
        assert!(Prefix::parse("XY").is_err());
        assert!(Prefix::parse("FF12").is_err()); // reserved
        let p = Prefix::parse("12345678ABCDEF01").unwrap(); // 16
        assert_eq!(p.nibbles, 16);
        assert_eq!(p.bytes, [0x12, 0x34, 0x56, 0x78, 0xAB, 0xCD, 0xEF, 0x01]);
    }

    #[test]
    fn matches_long_prefixes() {
        // 12 nibbles (6 bytes) exact + odd trailing nibble cases.
        let p = Prefix::parse("123456789ABC").unwrap();
        assert!(p.matches(&pubkey("123456789ABCDEEF00112233"))); // extends beyond prefix
        assert!(!p.matches(&pubkey("123456789ABD00")));
        let odd = Prefix::parse("123456789").unwrap(); // 9 nibbles
        assert!(odd.matches(&pubkey("12345678900000")));
        assert!(!odd.matches(&pubkey("123456781000")));
    }

    #[test]
    fn u64_mask_covers_all_lengths() {
        // Each nibble adds 4 mask bits from the top of the 64-bit window.
        for n in 1..=16usize {
            let hexstr: String = "123456789ABCDEF0".chars().take(n).collect();
            // avoid reserved-prefix rejection
            let hexstr = if hexstr.starts_with("FF") || hexstr.starts_with("00") {
                format!("A{}", &hexstr[1..])
            } else {
                hexstr
            };
            let p = Prefix::parse(&hexstr).unwrap();
            let (value, mask) = p.as_u64_and_mask();
            let expected_mask = if n >= 16 {
                u64::MAX
            } else {
                u64::MAX << (64 - 4 * n)
            };
            assert_eq!(mask, expected_mask, "mask wrong for {n} nibbles");
            assert_eq!(value & !mask, 0, "value has bits outside mask for {n}");
            // A key built from the packed bytes must satisfy both matches() and
            // the masked u64 compare consistently.
            let mut key = [0u8; 32];
            key[..8].copy_from_slice(&p.bytes);
            assert!(p.matches(&key));
            let key_u64 = u64::from_be_bytes(key[..8].try_into().unwrap());
            assert_eq!(key_u64 & mask, value);
        }
    }
}
