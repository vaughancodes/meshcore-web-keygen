//! Reference implementation of the field / point arithmetic used by the GPU
//! compute shader (`shader.wgsl`).
//!
//! The shader cannot use 64-bit integers, so field elements are represented as
//! 16 little-endian limbs of 16 bits each, and every operation here is written
//! with the exact same algorithm and bounds as the WGSL transcription. That
//! lets us unit-test the shader's math on the CPU against curve25519-dalek and
//! num-bigint, and it is also used to prepare the uniform data (start point,
//! step point) uploaded to the GPU.
//!
//! Invariant: every `Fe` produced by `propagate` (i.e. by any public op here)
//! has all limbs < 2^16 and total value < 2^256 - 2^240, which keeps the
//! borrow-free subtraction in `fe_sub` non-negative.

/// Field element: 16 limbs x 16 bits, little-endian. Value = sum(limb[i] << 16i).
pub type Fe = [u32; 16];

pub const FE_ZERO: Fe = [0; 16];
pub const FE_ONE: Fe = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

/// p = 2^255 - 19
const P_LIMBS: Fe = [
    0xFFED, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF,
    0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0x7FFF,
];

/// 2p = 2^256 - 38 (fits in 16 limbs)
const TWO_P: Fe = [
    0xFFDA, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF,
    0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF,
];

/// Subtract p in place if the value is >= p (branch on the borrow).
fn cond_sub_p(t: &mut Fe) {
    let mut r = [0u32; 16];
    let mut borrow: i32 = 0;
    for i in 0..16 {
        let v = t[i] as i32 - P_LIMBS[i] as i32 + borrow;
        r[i] = (v & 0xFFFF) as u32;
        borrow = v >> 16; // arithmetic shift: 0 or -1
    }
    if borrow == 0 {
        *t = r;
    }
}

/// Carry-propagate limbs (each < 2^28) into canonical 16-bit limbs, folding
/// overflow past 2^256 back in via 2^256 = 38 (mod p). Guarantees the output
/// value is < 2^256 - 2^240 (see module invariant).
fn propagate(t: &mut Fe) {
    let mut carry: u32 = 0;
    for i in 0..16 {
        let v = t[i] + carry;
        t[i] = v & 0xFFFF;
        carry = v >> 16;
    }
    // carry * 2^256 = carry * 38 (mod p); carry < 2^12, so carry * 38 < 2^18
    let mut c = carry * 38;
    let mut i = 0;
    while c != 0 && i < 16 {
        let v = t[i] + c;
        t[i] = v & 0xFFFF;
        c = v >> 16;
        i += 1;
    }
    // c can only be non-zero here if limbs 0..15 were all 0xFFFF; the value is
    // then tiny mod p. Fold once more (c is 0 or 1).
    if c != 0 {
        let v = t[0] + c * 38;
        t[0] = v & 0xFFFF;
        // v < 2^16 + 76, no further carry possible after the line above
        // because t[0] was 0 (it just wrapped from 0xFFFF + carry).
    }
    // Keep the module invariant: if limb15 is 0xFFFF the value may be as large
    // as 2^256 - 1; reduce once so fe_sub's "a + 2p - b" can never underflow.
    if t[15] == 0xFFFF {
        cond_sub_p(t);
    }
}

pub fn fe_add(a: &Fe, b: &Fe) -> Fe {
    let mut t = [0u32; 16];
    for i in 0..16 {
        t[i] = a[i] + b[i];
    }
    propagate(&mut t);
    t
}

pub fn fe_sub(a: &Fe, b: &Fe) -> Fe {
    // a - b + 2p, computed with a signed carry chain. Since b < 2^256 - 2^240
    // (module invariant) the total is positive.
    let mut t = [0u32; 16];
    let mut carry: i32 = 0;
    for i in 0..16 {
        let v = a[i] as i32 + TWO_P[i] as i32 - b[i] as i32 + carry;
        t[i] = (v & 0xFFFF) as u32;
        carry = v >> 16; // arithmetic shift
    }
    // carry >= 0 counts multiples of 2^256; fold via *38.
    let mut c = (carry as u32) * 38;
    let mut i = 0;
    while c != 0 && i < 16 {
        let v = t[i] + c;
        t[i] = v & 0xFFFF;
        c = v >> 16;
        i += 1;
    }
    propagate(&mut t);
    t
}

pub fn fe_neg(a: &Fe) -> Fe {
    fe_sub(&FE_ZERO, a)
}

/// Schoolbook 16x16 multiply, accumulating 16-bit half-products in u32 columns
/// (never exceeds u32), then folding the high 256 bits via 2^256 = 38.
pub fn fe_mul(a: &Fe, b: &Fe) -> Fe {
    // Column sums of product low/high halves. Column k has <= 16 products, and
    // each half is < 2^16, so sums stay < 2^20.
    let mut sum_lo = [0u32; 31];
    let mut sum_hi = [0u32; 31];
    for i in 0..16 {
        for j in 0..16 {
            let p = a[i] * b[j]; // both < 2^16, product < 2^32
            sum_lo[i + j] += p & 0xFFFF;
            sum_hi[i + j] += p >> 16;
        }
    }
    // u(k) = sum_lo[k] + sum_hi[k-1] for k in 0..32 (high halves shift up one
    // 16-bit column). u(k) < 2^21. Low 16 columns are the low 256 bits, high 16
    // columns fold in multiplied by 38.
    let u = |k: usize| -> u32 {
        let lo = if k < 31 { sum_lo[k] } else { 0 };
        let hi = if k > 0 && k - 1 < 31 { sum_hi[k - 1] } else { 0 };
        lo + hi
    };
    let mut t = [0u32; 16];
    for k in 0..16 {
        t[k] = u(k) + 38 * u(k + 16); // < 2^21 + 38 * 2^21 < 2^27
    }
    propagate(&mut t);
    t
}

pub fn fe_square(a: &Fe) -> Fe {
    fe_mul(a, a)
}

fn pow2k(z: &Fe, k: u32) -> Fe {
    let mut t = *z;
    for _ in 0..k {
        t = fe_square(&t);
    }
    t
}

/// z^(p-2) = z^(2^255 - 21), the field inverse (for z != 0).
pub fn fe_invert(z: &Fe) -> Fe {
    let z2 = fe_square(z); // 2
    let z4 = fe_square(&z2); // 4
    let z8 = fe_square(&z4); // 8
    let z9 = fe_mul(&z8, z); // 9
    let z11 = fe_mul(&z9, &z2); // 11
    let z22 = fe_square(&z11); // 22
    let z_5_0 = fe_mul(&z22, &z9); // 2^5 - 1
    let t = pow2k(&z_5_0, 5);
    let z_10_0 = fe_mul(&t, &z_5_0); // 2^10 - 1
    let t = pow2k(&z_10_0, 10);
    let z_20_0 = fe_mul(&t, &z_10_0); // 2^20 - 1
    let t = pow2k(&z_20_0, 20);
    let z_40_0 = fe_mul(&t, &z_20_0); // 2^40 - 1
    let t = pow2k(&z_40_0, 10);
    let z_50_0 = fe_mul(&t, &z_10_0); // 2^50 - 1
    let t = pow2k(&z_50_0, 50);
    let z_100_0 = fe_mul(&t, &z_50_0); // 2^100 - 1
    let t = pow2k(&z_100_0, 100);
    let z_200_0 = fe_mul(&t, &z_100_0); // 2^200 - 1
    let t = pow2k(&z_200_0, 50);
    let z_250_0 = fe_mul(&t, &z_50_0); // 2^250 - 1
    let t = pow2k(&z_250_0, 5); // 2^255 - 2^5
    fe_mul(&t, &z11) // 2^255 - 21
}

pub fn fe_from_bytes(b: &[u8; 32]) -> Fe {
    let mut t = [0u32; 16];
    for i in 0..16 {
        t[i] = b[2 * i] as u32 | ((b[2 * i + 1] as u32) << 8);
    }
    t
}

/// Canonical (fully reduced) little-endian encoding.
pub fn fe_to_bytes(a: &Fe) -> [u8; 32] {
    let mut t = *a;
    propagate(&mut t);
    // value < 2^256 < 2p + 76, so at most two subtractions reach [0, p)
    cond_sub_p(&mut t);
    cond_sub_p(&mut t);
    let mut b = [0u8; 32];
    for i in 0..16 {
        b[2 * i] = (t[i] & 0xFF) as u8;
        b[2 * i + 1] = (t[i] >> 8) as u8;
    }
    b
}

// ---------------------------------------------------------------------------
// Point arithmetic on the twisted Edwards curve -x^2 + y^2 = 1 + d x^2 y^2
// ---------------------------------------------------------------------------

/// Extended homogeneous coordinates (X : Y : Z : T), with T = XY/Z.
#[derive(Clone, Copy, Debug)]
pub struct Ext {
    pub x: Fe,
    pub y: Fe,
    pub z: Fe,
    pub t: Fe,
}

/// Precomputed form of a point used as the addend: (Y+X, Y-X, Z, 2dT).
#[derive(Clone, Copy, Debug)]
pub struct Cached {
    pub yplusx: Fe,
    pub yminusx: Fe,
    pub z: Fe,
    pub t2d: Fe,
}

pub fn ext_identity() -> Ext {
    Ext {
        x: FE_ZERO,
        y: FE_ONE,
        z: FE_ONE,
        t: FE_ZERO,
    }
}

/// d = -121665/121666 mod p, derived with field ops (no memorized constant).
pub fn edwards_d() -> Fe {
    let mut n121665 = FE_ZERO;
    n121665[0] = 121665 & 0xFFFF;
    n121665[1] = 121665 >> 16;
    let mut n121666 = FE_ZERO;
    n121666[0] = 121666 & 0xFFFF;
    n121666[1] = 121666 >> 16;
    fe_mul(&fe_neg(&n121665), &fe_invert(&n121666))
}

pub fn to_cached(p: &Ext, d2: &Fe) -> Cached {
    Cached {
        yplusx: fe_add(&p.y, &p.x),
        yminusx: fe_sub(&p.y, &p.x),
        z: p.z,
        t2d: fe_mul(&p.t, d2),
    }
}

/// Unified addition (EFD add-2008-hwcd-3, a = -1). Complete: handles identity
/// and doubling inputs correctly.
pub fn ext_add_cached(p: &Ext, q: &Cached) -> Ext {
    let a = fe_mul(&fe_sub(&p.y, &p.x), &q.yminusx);
    let b = fe_mul(&fe_add(&p.y, &p.x), &q.yplusx);
    let c = fe_mul(&p.t, &q.t2d);
    let zz = fe_mul(&p.z, &q.z);
    let d = fe_add(&zz, &zz);
    let e = fe_sub(&b, &a);
    let f = fe_sub(&d, &c);
    let g = fe_add(&d, &c);
    let h = fe_add(&b, &a);
    Ext {
        x: fe_mul(&e, &f),
        y: fe_mul(&g, &h),
        z: fe_mul(&f, &g),
        t: fe_mul(&e, &h),
    }
}

/// Doubling (EFD dbl-2008-hwcd, a = -1).
pub fn ext_double(p: &Ext) -> Ext {
    let a = fe_square(&p.x);
    let b = fe_square(&p.y);
    let zz = fe_square(&p.z);
    let c = fe_add(&zz, &zz);
    let d = fe_neg(&a);
    let xy = fe_add(&p.x, &p.y);
    let e = fe_sub(&fe_sub(&fe_square(&xy), &a), &b);
    let g = fe_add(&d, &b);
    let f = fe_sub(&g, &c);
    let h = fe_sub(&d, &b);
    Ext {
        x: fe_mul(&e, &f),
        y: fe_mul(&g, &h),
        z: fe_mul(&f, &g),
        t: fe_mul(&e, &h),
    }
}

/// Compressed Edwards encoding: y bytes with the sign of x in the top bit.
pub fn compress(p: &Ext) -> [u8; 32] {
    let zinv = fe_invert(&p.z);
    let x = fe_mul(&p.x, &zinv);
    let y = fe_mul(&p.y, &zinv);
    let mut b = fe_to_bytes(&y);
    let xb = fe_to_bytes(&x);
    b[31] |= (xb[0] & 1) << 7;
    b
}

/// First four bytes of the compressed encoding packed big-endian-first into a
/// u32 (matching the hex-string prefix order). Mirrors the shader's fast path,
/// which skips computing x since <= 8 hex chars never touch byte 31.
pub fn compress_prefix32(p: &Ext) -> u32 {
    let zinv = fe_invert(&p.z);
    let y = fe_mul(&p.y, &zinv);
    let b = fe_to_bytes(&y);
    ((b[0] as u32) << 24) | ((b[1] as u32) << 16) | ((b[2] as u32) << 8) | (b[3] as u32)
}

/// First eight bytes of the compressed encoding as (hi, lo): hi = bytes 0..4,
/// lo = bytes 4..8, each big-endian. Mirrors the shader's `prefix64_from_yaffine`
/// exactly, so a test against `compress` locks the byte layout the GPU uses for
/// prefixes of 9..16 hex chars.
pub fn compress_prefix64(p: &Ext) -> (u32, u32) {
    let zinv = fe_invert(&p.z);
    let y = fe_mul(&p.y, &zinv);
    let b = fe_to_bytes(&y);
    let hi = ((b[0] as u32) << 24) | ((b[1] as u32) << 16) | ((b[2] as u32) << 8) | (b[3] as u32);
    let lo = ((b[4] as u32) << 24) | ((b[5] as u32) << 16) | ((b[6] as u32) << 8) | (b[7] as u32);
    (hi, lo)
}

/// Scalar multiplication of a cached point by a 256-bit little-endian scalar,
/// starting from `base` (i.e. returns base_add + scalar * Q). Host-side only.
pub fn scalar_mul_cached(scalar_le: &[u8; 32], q: &Cached) -> Ext {
    let mut acc = ext_identity();
    for byte_idx in (0..32).rev() {
        for bit in (0..8).rev() {
            acc = ext_double(&acc);
            if (scalar_le[byte_idx] >> bit) & 1 == 1 {
                acc = ext_add_cached(&acc, q);
            }
        }
    }
    acc
}

/// Ed25519 basepoint in extended coordinates.
/// y = 4/5 is derived; x is the standard constant (validated by unit tests
/// against curve25519-dalek).
pub fn basepoint() -> Ext {
    // x = 15112221349535400772501151409588531511454012693041857206046113283949847762202
    //   = 0x216936D3CD6E53FEC0A4E231FDD6DC5C692CC7609525A7B2C9562D608F25D51A
    let x_le: [u8; 32] = [
        0x1A, 0xD5, 0x25, 0x8F, 0x60, 0x2D, 0x56, 0xC9, 0xB2, 0xA7, 0x25, 0x95, 0x60, 0xC7,
        0x2C, 0x69, 0x5C, 0xDC, 0xD6, 0xFD, 0x31, 0xE2, 0xA4, 0xC0, 0xFE, 0x53, 0x6E, 0xCD,
        0xD3, 0x36, 0x69, 0x21,
    ];
    let x = fe_from_bytes(&x_le);
    let mut five = FE_ZERO;
    five[0] = 5;
    let mut four = FE_ZERO;
    four[0] = 4;
    let y = fe_mul(&four, &fe_invert(&five));
    Ext {
        x,
        y,
        z: FE_ONE,
        t: fe_mul(&x, &y),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use curve25519_dalek::constants::ED25519_BASEPOINT_POINT;
    use curve25519_dalek::edwards::EdwardsPoint;
    use curve25519_dalek::scalar::Scalar;
    use num_bigint::BigUint;
    use num_traits::One;

    fn p_big() -> BigUint {
        (BigUint::one() << 255u32) - BigUint::from(19u32)
    }

    fn fe_to_big(a: &Fe) -> BigUint {
        BigUint::from_bytes_le(&fe_to_bytes(a))
    }

    fn big_to_fe(v: &BigUint) -> Fe {
        let bytes = v.to_bytes_le();
        let mut b = [0u8; 32];
        b[..bytes.len()].copy_from_slice(&bytes);
        fe_from_bytes(&b)
    }

    fn rand_fe(rng_state: &mut u64) -> Fe {
        // Simple deterministic xorshift for reproducible tests.
        let mut b = [0u8; 32];
        for chunk in b.chunks_mut(8) {
            *rng_state ^= *rng_state << 13;
            *rng_state ^= *rng_state >> 7;
            *rng_state ^= *rng_state << 17;
            chunk.copy_from_slice(&rng_state.to_le_bytes());
        }
        b[31] &= 0x7F;
        fe_from_bytes(&b)
    }

    #[test]
    fn field_ops_match_bigint() {
        let p = p_big();
        let mut s = 0x1234_5678_9ABC_DEF1u64;
        for _ in 0..500 {
            let a = rand_fe(&mut s);
            let b = rand_fe(&mut s);
            let (ab, bb) = (fe_to_big(&a), fe_to_big(&b));
            assert_eq!(fe_to_big(&fe_add(&a, &b)), (&ab + &bb) % &p);
            assert_eq!(fe_to_big(&fe_sub(&a, &b)), ((&p + &ab) - &bb) % &p);
            assert_eq!(fe_to_big(&fe_mul(&a, &b)), (&ab * &bb) % &p);
        }
    }

    #[test]
    fn field_ops_edge_cases() {
        let p = p_big();
        // Values near p and near 2^256 folding boundaries.
        let cases: Vec<BigUint> = vec![
            BigUint::from(0u32),
            BigUint::one(),
            &p - BigUint::one(),
            p.clone() % &p, // 0
            BigUint::from(19u32),
            (BigUint::one() << 255u32) - BigUint::from(20u32), // p - 1
        ];
        for a in &cases {
            for b in &cases {
                let fa = big_to_fe(a);
                let fb = big_to_fe(b);
                assert_eq!(fe_to_big(&fe_add(&fa, &fb)), (a + b) % &p);
                assert_eq!(fe_to_big(&fe_sub(&fa, &fb)), ((&p + a) - b) % &p);
                assert_eq!(fe_to_big(&fe_mul(&fa, &fb)), (a * b) % &p);
            }
        }
    }

    #[test]
    fn invert_matches_bigint() {
        let p = p_big();
        let mut s = 0xDEAD_BEEF_CAFE_1234u64;
        for _ in 0..20 {
            let a = rand_fe(&mut s);
            let inv = fe_invert(&a);
            assert_eq!(
                fe_to_big(&fe_mul(&a, &inv)) % &p,
                BigUint::one(),
                "a * a^-1 != 1"
            );
        }
    }

    #[test]
    fn basepoint_compresses_to_dalek() {
        let b = basepoint();
        assert_eq!(
            compress(&b),
            ED25519_BASEPOINT_POINT.compress().to_bytes(),
            "basepoint constant is wrong"
        );
    }

    #[test]
    fn double_and_add_match_dalek() {
        let d2 = {
            let d = edwards_d();
            fe_add(&d, &d)
        };
        let b = basepoint();
        let bc = to_cached(&b, &d2);

        // 2B via double, 3B via add
        let b2 = ext_double(&b);
        let b3 = ext_add_cached(&b2, &bc);
        let dalek_b2 = ED25519_BASEPOINT_POINT + ED25519_BASEPOINT_POINT;
        let dalek_b3 = dalek_b2 + ED25519_BASEPOINT_POINT;
        assert_eq!(compress(&b2), dalek_b2.compress().to_bytes());
        assert_eq!(compress(&b3), dalek_b3.compress().to_bytes());

        // identity handling in the unified formulas
        let id = ext_identity();
        let id2 = ext_double(&id);
        let b_from_id = ext_add_cached(&id, &bc);
        assert_eq!(compress(&id2), compress(&id));
        assert_eq!(compress(&b_from_id), compress(&b));
    }

    #[test]
    fn scalar_mul_matches_dalek() {
        let d2 = {
            let d = edwards_d();
            fe_add(&d, &d)
        };
        let bc = to_cached(&basepoint(), &d2);
        let mut s = 0x0F0F_1111_2222_3333u64;
        for _ in 0..10 {
            let mut scalar_bytes = [0u8; 32];
            for chunk in scalar_bytes.chunks_mut(8) {
                s ^= s << 13;
                s ^= s >> 7;
                s ^= s << 17;
                chunk.copy_from_slice(&s.to_le_bytes());
            }
            // Keep it a valid clamped-style scalar range check-free: compare as
            // raw scalar multiple using dalek's Scalar (mod l) would differ, so
            // instead use small-ish scalars where mod l is a no-op.
            scalar_bytes[31] &= 0x0F;
            let ours = scalar_mul_cached(&scalar_bytes, &bc);
            let dalek = EdwardsPoint::mul_base(&Scalar::from_bytes_mod_order(scalar_bytes));
            assert_eq!(compress(&ours), dalek.compress().to_bytes());
        }
    }

    #[test]
    fn compress_prefix32_matches_compress() {
        let b2 = ext_double(&basepoint());
        let full = compress(&b2);
        let expected = ((full[0] as u32) << 24)
            | ((full[1] as u32) << 16)
            | ((full[2] as u32) << 8)
            | (full[3] as u32);
        assert_eq!(compress_prefix32(&b2), expected);
    }

    #[test]
    fn compress_prefix64_matches_compress() {
        // Check the byte layout the shader uses for 9..16 hex-char prefixes
        // against the canonical compressed encoding, on several points.
        let mut p = basepoint();
        for _ in 0..8 {
            p = ext_double(&p);
            let full = compress(&p);
            let hi = ((full[0] as u32) << 24)
                | ((full[1] as u32) << 16)
                | ((full[2] as u32) << 8)
                | (full[3] as u32);
            let lo = ((full[4] as u32) << 24)
                | ((full[5] as u32) << 16)
                | ((full[6] as u32) << 8)
                | (full[7] as u32);
            assert_eq!(compress_prefix64(&p), (hi, lo));
        }
    }
}
