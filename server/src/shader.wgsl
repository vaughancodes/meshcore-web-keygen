// Ed25519 vanity-prefix search kernel.
//
// This is a transcription of server/src/refmath.rs (which is unit-tested
// against curve25519-dalek / num-bigint). Field elements are 16 little-endian
// limbs of 16 bits, stored in u32s, because WGSL has no 64-bit integers.
//
// Each thread walks candidate scalars k = k0 + 8*g for consecutive g by
// repeatedly adding the step point S = 8*B to a start point P0 + g0*S
// (P0 = k0*B), and checks the first 4 bytes of the compressed public key
// against the requested prefix. Matches report only the candidate index g;
// the host recomputes and verifies the actual key with curve25519-dalek.

alias Fe = array<u32, 16>;

const FE_ONE = Fe(1u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u);

// p = 2^255 - 19
const P = Fe(
    0xFFEDu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu,
    0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0x7FFFu);

// 2p = 2^256 - 38
const TWO_P = Fe(
    0xFFDAu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu,
    0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu, 0xFFFFu);

// ---- GENERATED FIELD OPS (do not edit by hand) ----
// Produced by server/scripts/gen_field_wgsl.py; same algorithms as
// server/src/refmath.rs, fully unrolled so every array index is a
// literal and the compiler can keep all limbs in registers.

fn fe_add(a: Fe, b: Fe) -> Fe {
    var t0 = a[0u] + b[0u];
    var t1 = a[1u] + b[1u];
    var t2 = a[2u] + b[2u];
    var t3 = a[3u] + b[3u];
    var t4 = a[4u] + b[4u];
    var t5 = a[5u] + b[5u];
    var t6 = a[6u] + b[6u];
    var t7 = a[7u] + b[7u];
    var t8 = a[8u] + b[8u];
    var t9 = a[9u] + b[9u];
    var t10 = a[10u] + b[10u];
    var t11 = a[11u] + b[11u];
    var t12 = a[12u] + b[12u];
    var t13 = a[13u] + b[13u];
    var t14 = a[14u] + b[14u];
    var t15 = a[15u] + b[15u];
    t1 += t0 >> 16u; t0 &= 0xFFFFu;
    t2 += t1 >> 16u; t1 &= 0xFFFFu;
    t3 += t2 >> 16u; t2 &= 0xFFFFu;
    t4 += t3 >> 16u; t3 &= 0xFFFFu;
    t5 += t4 >> 16u; t4 &= 0xFFFFu;
    t6 += t5 >> 16u; t5 &= 0xFFFFu;
    t7 += t6 >> 16u; t6 &= 0xFFFFu;
    t8 += t7 >> 16u; t7 &= 0xFFFFu;
    t9 += t8 >> 16u; t8 &= 0xFFFFu;
    t10 += t9 >> 16u; t9 &= 0xFFFFu;
    t11 += t10 >> 16u; t10 &= 0xFFFFu;
    t12 += t11 >> 16u; t11 &= 0xFFFFu;
    t13 += t12 >> 16u; t12 &= 0xFFFFu;
    t14 += t13 >> 16u; t13 &= 0xFFFFu;
    t15 += t14 >> 16u; t14 &= 0xFFFFu;
    var carry_fold = (t15 >> 16u) * 38u; t15 &= 0xFFFFu;
    t0 += carry_fold;
    t1 += t0 >> 16u; t0 &= 0xFFFFu;
    t2 += t1 >> 16u; t1 &= 0xFFFFu;
    t3 += t2 >> 16u; t2 &= 0xFFFFu;
    t4 += t3 >> 16u; t3 &= 0xFFFFu;
    t5 += t4 >> 16u; t4 &= 0xFFFFu;
    t6 += t5 >> 16u; t5 &= 0xFFFFu;
    t7 += t6 >> 16u; t6 &= 0xFFFFu;
    t8 += t7 >> 16u; t7 &= 0xFFFFu;
    t9 += t8 >> 16u; t8 &= 0xFFFFu;
    t10 += t9 >> 16u; t9 &= 0xFFFFu;
    t11 += t10 >> 16u; t10 &= 0xFFFFu;
    t12 += t11 >> 16u; t11 &= 0xFFFFu;
    t13 += t12 >> 16u; t12 &= 0xFFFFu;
    t14 += t13 >> 16u; t13 &= 0xFFFFu;
    t15 += t14 >> 16u; t14 &= 0xFFFFu;
    t0 += (t15 >> 16u) * 38u; t15 &= 0xFFFFu;
    if (t15 == 0xFFFFu) {
        var borrow: i32 = 0;
        let d0 = i32(t0) - 0xffed + borrow; borrow = d0 >> 16u;
        let d1 = i32(t1) - 0xffff + borrow; borrow = d1 >> 16u;
        let d2 = i32(t2) - 0xffff + borrow; borrow = d2 >> 16u;
        let d3 = i32(t3) - 0xffff + borrow; borrow = d3 >> 16u;
        let d4 = i32(t4) - 0xffff + borrow; borrow = d4 >> 16u;
        let d5 = i32(t5) - 0xffff + borrow; borrow = d5 >> 16u;
        let d6 = i32(t6) - 0xffff + borrow; borrow = d6 >> 16u;
        let d7 = i32(t7) - 0xffff + borrow; borrow = d7 >> 16u;
        let d8 = i32(t8) - 0xffff + borrow; borrow = d8 >> 16u;
        let d9 = i32(t9) - 0xffff + borrow; borrow = d9 >> 16u;
        let d10 = i32(t10) - 0xffff + borrow; borrow = d10 >> 16u;
        let d11 = i32(t11) - 0xffff + borrow; borrow = d11 >> 16u;
        let d12 = i32(t12) - 0xffff + borrow; borrow = d12 >> 16u;
        let d13 = i32(t13) - 0xffff + borrow; borrow = d13 >> 16u;
        let d14 = i32(t14) - 0xffff + borrow; borrow = d14 >> 16u;
        let d15 = i32(t15) - 0x7fff + borrow; borrow = d15 >> 16u;
        if (borrow == 0) {
            t0 = u32(d0 & 0xFFFF);
            t1 = u32(d1 & 0xFFFF);
            t2 = u32(d2 & 0xFFFF);
            t3 = u32(d3 & 0xFFFF);
            t4 = u32(d4 & 0xFFFF);
            t5 = u32(d5 & 0xFFFF);
            t6 = u32(d6 & 0xFFFF);
            t7 = u32(d7 & 0xFFFF);
            t8 = u32(d8 & 0xFFFF);
            t9 = u32(d9 & 0xFFFF);
            t10 = u32(d10 & 0xFFFF);
            t11 = u32(d11 & 0xFFFF);
            t12 = u32(d12 & 0xFFFF);
            t13 = u32(d13 & 0xFFFF);
            t14 = u32(d14 & 0xFFFF);
            t15 = u32(d15 & 0xFFFF);
        }
    }
    var r: Fe;
    r[0u] = t0;
    r[1u] = t1;
    r[2u] = t2;
    r[3u] = t3;
    r[4u] = t4;
    r[5u] = t5;
    r[6u] = t6;
    r[7u] = t7;
    r[8u] = t8;
    r[9u] = t9;
    r[10u] = t10;
    r[11u] = t11;
    r[12u] = t12;
    r[13u] = t13;
    r[14u] = t14;
    r[15u] = t15;
    return r;
}

fn fe_sub(a: Fe, b: Fe) -> Fe {
    var sc: i32 = 0;
    let s0 = i32(a[0u]) + 0xffda - i32(b[0u]) + sc; sc = s0 >> 16u;
    let s1 = i32(a[1u]) + 0xffff - i32(b[1u]) + sc; sc = s1 >> 16u;
    let s2 = i32(a[2u]) + 0xffff - i32(b[2u]) + sc; sc = s2 >> 16u;
    let s3 = i32(a[3u]) + 0xffff - i32(b[3u]) + sc; sc = s3 >> 16u;
    let s4 = i32(a[4u]) + 0xffff - i32(b[4u]) + sc; sc = s4 >> 16u;
    let s5 = i32(a[5u]) + 0xffff - i32(b[5u]) + sc; sc = s5 >> 16u;
    let s6 = i32(a[6u]) + 0xffff - i32(b[6u]) + sc; sc = s6 >> 16u;
    let s7 = i32(a[7u]) + 0xffff - i32(b[7u]) + sc; sc = s7 >> 16u;
    let s8 = i32(a[8u]) + 0xffff - i32(b[8u]) + sc; sc = s8 >> 16u;
    let s9 = i32(a[9u]) + 0xffff - i32(b[9u]) + sc; sc = s9 >> 16u;
    let s10 = i32(a[10u]) + 0xffff - i32(b[10u]) + sc; sc = s10 >> 16u;
    let s11 = i32(a[11u]) + 0xffff - i32(b[11u]) + sc; sc = s11 >> 16u;
    let s12 = i32(a[12u]) + 0xffff - i32(b[12u]) + sc; sc = s12 >> 16u;
    let s13 = i32(a[13u]) + 0xffff - i32(b[13u]) + sc; sc = s13 >> 16u;
    let s14 = i32(a[14u]) + 0xffff - i32(b[14u]) + sc; sc = s14 >> 16u;
    let s15 = i32(a[15u]) + 0xffff - i32(b[15u]) + sc; sc = s15 >> 16u;
    var t0 = u32(s0 & 0xFFFF);
    var t1 = u32(s1 & 0xFFFF);
    var t2 = u32(s2 & 0xFFFF);
    var t3 = u32(s3 & 0xFFFF);
    var t4 = u32(s4 & 0xFFFF);
    var t5 = u32(s5 & 0xFFFF);
    var t6 = u32(s6 & 0xFFFF);
    var t7 = u32(s7 & 0xFFFF);
    var t8 = u32(s8 & 0xFFFF);
    var t9 = u32(s9 & 0xFFFF);
    var t10 = u32(s10 & 0xFFFF);
    var t11 = u32(s11 & 0xFFFF);
    var t12 = u32(s12 & 0xFFFF);
    var t13 = u32(s13 & 0xFFFF);
    var t14 = u32(s14 & 0xFFFF);
    var t15 = u32(s15 & 0xFFFF);
    t0 += u32(sc) * 38u;
    t1 += t0 >> 16u; t0 &= 0xFFFFu;
    t2 += t1 >> 16u; t1 &= 0xFFFFu;
    t3 += t2 >> 16u; t2 &= 0xFFFFu;
    t4 += t3 >> 16u; t3 &= 0xFFFFu;
    t5 += t4 >> 16u; t4 &= 0xFFFFu;
    t6 += t5 >> 16u; t5 &= 0xFFFFu;
    t7 += t6 >> 16u; t6 &= 0xFFFFu;
    t8 += t7 >> 16u; t7 &= 0xFFFFu;
    t9 += t8 >> 16u; t8 &= 0xFFFFu;
    t10 += t9 >> 16u; t9 &= 0xFFFFu;
    t11 += t10 >> 16u; t10 &= 0xFFFFu;
    t12 += t11 >> 16u; t11 &= 0xFFFFu;
    t13 += t12 >> 16u; t12 &= 0xFFFFu;
    t14 += t13 >> 16u; t13 &= 0xFFFFu;
    t15 += t14 >> 16u; t14 &= 0xFFFFu;
    var carry_fold = (t15 >> 16u) * 38u; t15 &= 0xFFFFu;
    t0 += carry_fold;
    t1 += t0 >> 16u; t0 &= 0xFFFFu;
    t2 += t1 >> 16u; t1 &= 0xFFFFu;
    t3 += t2 >> 16u; t2 &= 0xFFFFu;
    t4 += t3 >> 16u; t3 &= 0xFFFFu;
    t5 += t4 >> 16u; t4 &= 0xFFFFu;
    t6 += t5 >> 16u; t5 &= 0xFFFFu;
    t7 += t6 >> 16u; t6 &= 0xFFFFu;
    t8 += t7 >> 16u; t7 &= 0xFFFFu;
    t9 += t8 >> 16u; t8 &= 0xFFFFu;
    t10 += t9 >> 16u; t9 &= 0xFFFFu;
    t11 += t10 >> 16u; t10 &= 0xFFFFu;
    t12 += t11 >> 16u; t11 &= 0xFFFFu;
    t13 += t12 >> 16u; t12 &= 0xFFFFu;
    t14 += t13 >> 16u; t13 &= 0xFFFFu;
    t15 += t14 >> 16u; t14 &= 0xFFFFu;
    t0 += (t15 >> 16u) * 38u; t15 &= 0xFFFFu;
    if (t15 == 0xFFFFu) {
        var borrow: i32 = 0;
        let d0 = i32(t0) - 0xffed + borrow; borrow = d0 >> 16u;
        let d1 = i32(t1) - 0xffff + borrow; borrow = d1 >> 16u;
        let d2 = i32(t2) - 0xffff + borrow; borrow = d2 >> 16u;
        let d3 = i32(t3) - 0xffff + borrow; borrow = d3 >> 16u;
        let d4 = i32(t4) - 0xffff + borrow; borrow = d4 >> 16u;
        let d5 = i32(t5) - 0xffff + borrow; borrow = d5 >> 16u;
        let d6 = i32(t6) - 0xffff + borrow; borrow = d6 >> 16u;
        let d7 = i32(t7) - 0xffff + borrow; borrow = d7 >> 16u;
        let d8 = i32(t8) - 0xffff + borrow; borrow = d8 >> 16u;
        let d9 = i32(t9) - 0xffff + borrow; borrow = d9 >> 16u;
        let d10 = i32(t10) - 0xffff + borrow; borrow = d10 >> 16u;
        let d11 = i32(t11) - 0xffff + borrow; borrow = d11 >> 16u;
        let d12 = i32(t12) - 0xffff + borrow; borrow = d12 >> 16u;
        let d13 = i32(t13) - 0xffff + borrow; borrow = d13 >> 16u;
        let d14 = i32(t14) - 0xffff + borrow; borrow = d14 >> 16u;
        let d15 = i32(t15) - 0x7fff + borrow; borrow = d15 >> 16u;
        if (borrow == 0) {
            t0 = u32(d0 & 0xFFFF);
            t1 = u32(d1 & 0xFFFF);
            t2 = u32(d2 & 0xFFFF);
            t3 = u32(d3 & 0xFFFF);
            t4 = u32(d4 & 0xFFFF);
            t5 = u32(d5 & 0xFFFF);
            t6 = u32(d6 & 0xFFFF);
            t7 = u32(d7 & 0xFFFF);
            t8 = u32(d8 & 0xFFFF);
            t9 = u32(d9 & 0xFFFF);
            t10 = u32(d10 & 0xFFFF);
            t11 = u32(d11 & 0xFFFF);
            t12 = u32(d12 & 0xFFFF);
            t13 = u32(d13 & 0xFFFF);
            t14 = u32(d14 & 0xFFFF);
            t15 = u32(d15 & 0xFFFF);
        }
    }
    var r: Fe;
    r[0u] = t0;
    r[1u] = t1;
    r[2u] = t2;
    r[3u] = t3;
    r[4u] = t4;
    r[5u] = t5;
    r[6u] = t6;
    r[7u] = t7;
    r[8u] = t8;
    r[9u] = t9;
    r[10u] = t10;
    r[11u] = t11;
    r[12u] = t12;
    r[13u] = t13;
    r[14u] = t14;
    r[15u] = t15;
    return r;
}

fn fe_mul(a: Fe, b: Fe) -> Fe {
    let a0 = a[0u];
    let a1 = a[1u];
    let a2 = a[2u];
    let a3 = a[3u];
    let a4 = a[4u];
    let a5 = a[5u];
    let a6 = a[6u];
    let a7 = a[7u];
    let a8 = a[8u];
    let a9 = a[9u];
    let a10 = a[10u];
    let a11 = a[11u];
    let a12 = a[12u];
    let a13 = a[13u];
    let a14 = a[14u];
    let a15 = a[15u];
    let b0 = b[0u];
    let b1 = b[1u];
    let b2 = b[2u];
    let b3 = b[3u];
    let b4 = b[4u];
    let b5 = b[5u];
    let b6 = b[6u];
    let b7 = b[7u];
    let b8 = b[8u];
    let b9 = b[9u];
    let b10 = b[10u];
    let b11 = b[11u];
    let b12 = b[12u];
    let b13 = b[13u];
    let b14 = b[14u];
    let b15 = b[15u];
    var lo0 = 0u; var hi0 = 0u;
    var lo1 = 0u; var hi1 = 0u;
    var lo2 = 0u; var hi2 = 0u;
    var lo3 = 0u; var hi3 = 0u;
    var lo4 = 0u; var hi4 = 0u;
    var lo5 = 0u; var hi5 = 0u;
    var lo6 = 0u; var hi6 = 0u;
    var lo7 = 0u; var hi7 = 0u;
    var lo8 = 0u; var hi8 = 0u;
    var lo9 = 0u; var hi9 = 0u;
    var lo10 = 0u; var hi10 = 0u;
    var lo11 = 0u; var hi11 = 0u;
    var lo12 = 0u; var hi12 = 0u;
    var lo13 = 0u; var hi13 = 0u;
    var lo14 = 0u; var hi14 = 0u;
    var lo15 = 0u; var hi15 = 0u;
    var lo16 = 0u; var hi16 = 0u;
    var lo17 = 0u; var hi17 = 0u;
    var lo18 = 0u; var hi18 = 0u;
    var lo19 = 0u; var hi19 = 0u;
    var lo20 = 0u; var hi20 = 0u;
    var lo21 = 0u; var hi21 = 0u;
    var lo22 = 0u; var hi22 = 0u;
    var lo23 = 0u; var hi23 = 0u;
    var lo24 = 0u; var hi24 = 0u;
    var lo25 = 0u; var hi25 = 0u;
    var lo26 = 0u; var hi26 = 0u;
    var lo27 = 0u; var hi27 = 0u;
    var lo28 = 0u; var hi28 = 0u;
    var lo29 = 0u; var hi29 = 0u;
    var lo30 = 0u; var hi30 = 0u;
    var p: u32;
    p = a0 * b0; lo0 += p & 0xFFFFu; hi0 += p >> 16u;
    p = a0 * b1; lo1 += p & 0xFFFFu; hi1 += p >> 16u;
    p = a0 * b2; lo2 += p & 0xFFFFu; hi2 += p >> 16u;
    p = a0 * b3; lo3 += p & 0xFFFFu; hi3 += p >> 16u;
    p = a0 * b4; lo4 += p & 0xFFFFu; hi4 += p >> 16u;
    p = a0 * b5; lo5 += p & 0xFFFFu; hi5 += p >> 16u;
    p = a0 * b6; lo6 += p & 0xFFFFu; hi6 += p >> 16u;
    p = a0 * b7; lo7 += p & 0xFFFFu; hi7 += p >> 16u;
    p = a0 * b8; lo8 += p & 0xFFFFu; hi8 += p >> 16u;
    p = a0 * b9; lo9 += p & 0xFFFFu; hi9 += p >> 16u;
    p = a0 * b10; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a0 * b11; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a0 * b12; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a0 * b13; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a0 * b14; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a0 * b15; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a1 * b0; lo1 += p & 0xFFFFu; hi1 += p >> 16u;
    p = a1 * b1; lo2 += p & 0xFFFFu; hi2 += p >> 16u;
    p = a1 * b2; lo3 += p & 0xFFFFu; hi3 += p >> 16u;
    p = a1 * b3; lo4 += p & 0xFFFFu; hi4 += p >> 16u;
    p = a1 * b4; lo5 += p & 0xFFFFu; hi5 += p >> 16u;
    p = a1 * b5; lo6 += p & 0xFFFFu; hi6 += p >> 16u;
    p = a1 * b6; lo7 += p & 0xFFFFu; hi7 += p >> 16u;
    p = a1 * b7; lo8 += p & 0xFFFFu; hi8 += p >> 16u;
    p = a1 * b8; lo9 += p & 0xFFFFu; hi9 += p >> 16u;
    p = a1 * b9; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a1 * b10; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a1 * b11; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a1 * b12; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a1 * b13; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a1 * b14; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a1 * b15; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a2 * b0; lo2 += p & 0xFFFFu; hi2 += p >> 16u;
    p = a2 * b1; lo3 += p & 0xFFFFu; hi3 += p >> 16u;
    p = a2 * b2; lo4 += p & 0xFFFFu; hi4 += p >> 16u;
    p = a2 * b3; lo5 += p & 0xFFFFu; hi5 += p >> 16u;
    p = a2 * b4; lo6 += p & 0xFFFFu; hi6 += p >> 16u;
    p = a2 * b5; lo7 += p & 0xFFFFu; hi7 += p >> 16u;
    p = a2 * b6; lo8 += p & 0xFFFFu; hi8 += p >> 16u;
    p = a2 * b7; lo9 += p & 0xFFFFu; hi9 += p >> 16u;
    p = a2 * b8; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a2 * b9; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a2 * b10; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a2 * b11; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a2 * b12; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a2 * b13; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a2 * b14; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a2 * b15; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a3 * b0; lo3 += p & 0xFFFFu; hi3 += p >> 16u;
    p = a3 * b1; lo4 += p & 0xFFFFu; hi4 += p >> 16u;
    p = a3 * b2; lo5 += p & 0xFFFFu; hi5 += p >> 16u;
    p = a3 * b3; lo6 += p & 0xFFFFu; hi6 += p >> 16u;
    p = a3 * b4; lo7 += p & 0xFFFFu; hi7 += p >> 16u;
    p = a3 * b5; lo8 += p & 0xFFFFu; hi8 += p >> 16u;
    p = a3 * b6; lo9 += p & 0xFFFFu; hi9 += p >> 16u;
    p = a3 * b7; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a3 * b8; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a3 * b9; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a3 * b10; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a3 * b11; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a3 * b12; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a3 * b13; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a3 * b14; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a3 * b15; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a4 * b0; lo4 += p & 0xFFFFu; hi4 += p >> 16u;
    p = a4 * b1; lo5 += p & 0xFFFFu; hi5 += p >> 16u;
    p = a4 * b2; lo6 += p & 0xFFFFu; hi6 += p >> 16u;
    p = a4 * b3; lo7 += p & 0xFFFFu; hi7 += p >> 16u;
    p = a4 * b4; lo8 += p & 0xFFFFu; hi8 += p >> 16u;
    p = a4 * b5; lo9 += p & 0xFFFFu; hi9 += p >> 16u;
    p = a4 * b6; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a4 * b7; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a4 * b8; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a4 * b9; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a4 * b10; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a4 * b11; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a4 * b12; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a4 * b13; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a4 * b14; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a4 * b15; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a5 * b0; lo5 += p & 0xFFFFu; hi5 += p >> 16u;
    p = a5 * b1; lo6 += p & 0xFFFFu; hi6 += p >> 16u;
    p = a5 * b2; lo7 += p & 0xFFFFu; hi7 += p >> 16u;
    p = a5 * b3; lo8 += p & 0xFFFFu; hi8 += p >> 16u;
    p = a5 * b4; lo9 += p & 0xFFFFu; hi9 += p >> 16u;
    p = a5 * b5; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a5 * b6; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a5 * b7; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a5 * b8; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a5 * b9; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a5 * b10; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a5 * b11; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a5 * b12; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a5 * b13; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a5 * b14; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a5 * b15; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a6 * b0; lo6 += p & 0xFFFFu; hi6 += p >> 16u;
    p = a6 * b1; lo7 += p & 0xFFFFu; hi7 += p >> 16u;
    p = a6 * b2; lo8 += p & 0xFFFFu; hi8 += p >> 16u;
    p = a6 * b3; lo9 += p & 0xFFFFu; hi9 += p >> 16u;
    p = a6 * b4; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a6 * b5; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a6 * b6; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a6 * b7; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a6 * b8; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a6 * b9; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a6 * b10; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a6 * b11; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a6 * b12; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a6 * b13; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a6 * b14; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a6 * b15; lo21 += p & 0xFFFFu; hi21 += p >> 16u;
    p = a7 * b0; lo7 += p & 0xFFFFu; hi7 += p >> 16u;
    p = a7 * b1; lo8 += p & 0xFFFFu; hi8 += p >> 16u;
    p = a7 * b2; lo9 += p & 0xFFFFu; hi9 += p >> 16u;
    p = a7 * b3; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a7 * b4; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a7 * b5; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a7 * b6; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a7 * b7; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a7 * b8; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a7 * b9; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a7 * b10; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a7 * b11; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a7 * b12; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a7 * b13; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a7 * b14; lo21 += p & 0xFFFFu; hi21 += p >> 16u;
    p = a7 * b15; lo22 += p & 0xFFFFu; hi22 += p >> 16u;
    p = a8 * b0; lo8 += p & 0xFFFFu; hi8 += p >> 16u;
    p = a8 * b1; lo9 += p & 0xFFFFu; hi9 += p >> 16u;
    p = a8 * b2; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a8 * b3; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a8 * b4; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a8 * b5; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a8 * b6; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a8 * b7; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a8 * b8; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a8 * b9; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a8 * b10; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a8 * b11; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a8 * b12; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a8 * b13; lo21 += p & 0xFFFFu; hi21 += p >> 16u;
    p = a8 * b14; lo22 += p & 0xFFFFu; hi22 += p >> 16u;
    p = a8 * b15; lo23 += p & 0xFFFFu; hi23 += p >> 16u;
    p = a9 * b0; lo9 += p & 0xFFFFu; hi9 += p >> 16u;
    p = a9 * b1; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a9 * b2; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a9 * b3; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a9 * b4; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a9 * b5; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a9 * b6; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a9 * b7; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a9 * b8; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a9 * b9; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a9 * b10; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a9 * b11; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a9 * b12; lo21 += p & 0xFFFFu; hi21 += p >> 16u;
    p = a9 * b13; lo22 += p & 0xFFFFu; hi22 += p >> 16u;
    p = a9 * b14; lo23 += p & 0xFFFFu; hi23 += p >> 16u;
    p = a9 * b15; lo24 += p & 0xFFFFu; hi24 += p >> 16u;
    p = a10 * b0; lo10 += p & 0xFFFFu; hi10 += p >> 16u;
    p = a10 * b1; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a10 * b2; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a10 * b3; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a10 * b4; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a10 * b5; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a10 * b6; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a10 * b7; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a10 * b8; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a10 * b9; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a10 * b10; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a10 * b11; lo21 += p & 0xFFFFu; hi21 += p >> 16u;
    p = a10 * b12; lo22 += p & 0xFFFFu; hi22 += p >> 16u;
    p = a10 * b13; lo23 += p & 0xFFFFu; hi23 += p >> 16u;
    p = a10 * b14; lo24 += p & 0xFFFFu; hi24 += p >> 16u;
    p = a10 * b15; lo25 += p & 0xFFFFu; hi25 += p >> 16u;
    p = a11 * b0; lo11 += p & 0xFFFFu; hi11 += p >> 16u;
    p = a11 * b1; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a11 * b2; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a11 * b3; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a11 * b4; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a11 * b5; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a11 * b6; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a11 * b7; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a11 * b8; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a11 * b9; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a11 * b10; lo21 += p & 0xFFFFu; hi21 += p >> 16u;
    p = a11 * b11; lo22 += p & 0xFFFFu; hi22 += p >> 16u;
    p = a11 * b12; lo23 += p & 0xFFFFu; hi23 += p >> 16u;
    p = a11 * b13; lo24 += p & 0xFFFFu; hi24 += p >> 16u;
    p = a11 * b14; lo25 += p & 0xFFFFu; hi25 += p >> 16u;
    p = a11 * b15; lo26 += p & 0xFFFFu; hi26 += p >> 16u;
    p = a12 * b0; lo12 += p & 0xFFFFu; hi12 += p >> 16u;
    p = a12 * b1; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a12 * b2; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a12 * b3; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a12 * b4; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a12 * b5; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a12 * b6; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a12 * b7; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a12 * b8; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a12 * b9; lo21 += p & 0xFFFFu; hi21 += p >> 16u;
    p = a12 * b10; lo22 += p & 0xFFFFu; hi22 += p >> 16u;
    p = a12 * b11; lo23 += p & 0xFFFFu; hi23 += p >> 16u;
    p = a12 * b12; lo24 += p & 0xFFFFu; hi24 += p >> 16u;
    p = a12 * b13; lo25 += p & 0xFFFFu; hi25 += p >> 16u;
    p = a12 * b14; lo26 += p & 0xFFFFu; hi26 += p >> 16u;
    p = a12 * b15; lo27 += p & 0xFFFFu; hi27 += p >> 16u;
    p = a13 * b0; lo13 += p & 0xFFFFu; hi13 += p >> 16u;
    p = a13 * b1; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a13 * b2; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a13 * b3; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a13 * b4; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a13 * b5; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a13 * b6; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a13 * b7; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a13 * b8; lo21 += p & 0xFFFFu; hi21 += p >> 16u;
    p = a13 * b9; lo22 += p & 0xFFFFu; hi22 += p >> 16u;
    p = a13 * b10; lo23 += p & 0xFFFFu; hi23 += p >> 16u;
    p = a13 * b11; lo24 += p & 0xFFFFu; hi24 += p >> 16u;
    p = a13 * b12; lo25 += p & 0xFFFFu; hi25 += p >> 16u;
    p = a13 * b13; lo26 += p & 0xFFFFu; hi26 += p >> 16u;
    p = a13 * b14; lo27 += p & 0xFFFFu; hi27 += p >> 16u;
    p = a13 * b15; lo28 += p & 0xFFFFu; hi28 += p >> 16u;
    p = a14 * b0; lo14 += p & 0xFFFFu; hi14 += p >> 16u;
    p = a14 * b1; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a14 * b2; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a14 * b3; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a14 * b4; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a14 * b5; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a14 * b6; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a14 * b7; lo21 += p & 0xFFFFu; hi21 += p >> 16u;
    p = a14 * b8; lo22 += p & 0xFFFFu; hi22 += p >> 16u;
    p = a14 * b9; lo23 += p & 0xFFFFu; hi23 += p >> 16u;
    p = a14 * b10; lo24 += p & 0xFFFFu; hi24 += p >> 16u;
    p = a14 * b11; lo25 += p & 0xFFFFu; hi25 += p >> 16u;
    p = a14 * b12; lo26 += p & 0xFFFFu; hi26 += p >> 16u;
    p = a14 * b13; lo27 += p & 0xFFFFu; hi27 += p >> 16u;
    p = a14 * b14; lo28 += p & 0xFFFFu; hi28 += p >> 16u;
    p = a14 * b15; lo29 += p & 0xFFFFu; hi29 += p >> 16u;
    p = a15 * b0; lo15 += p & 0xFFFFu; hi15 += p >> 16u;
    p = a15 * b1; lo16 += p & 0xFFFFu; hi16 += p >> 16u;
    p = a15 * b2; lo17 += p & 0xFFFFu; hi17 += p >> 16u;
    p = a15 * b3; lo18 += p & 0xFFFFu; hi18 += p >> 16u;
    p = a15 * b4; lo19 += p & 0xFFFFu; hi19 += p >> 16u;
    p = a15 * b5; lo20 += p & 0xFFFFu; hi20 += p >> 16u;
    p = a15 * b6; lo21 += p & 0xFFFFu; hi21 += p >> 16u;
    p = a15 * b7; lo22 += p & 0xFFFFu; hi22 += p >> 16u;
    p = a15 * b8; lo23 += p & 0xFFFFu; hi23 += p >> 16u;
    p = a15 * b9; lo24 += p & 0xFFFFu; hi24 += p >> 16u;
    p = a15 * b10; lo25 += p & 0xFFFFu; hi25 += p >> 16u;
    p = a15 * b11; lo26 += p & 0xFFFFu; hi26 += p >> 16u;
    p = a15 * b12; lo27 += p & 0xFFFFu; hi27 += p >> 16u;
    p = a15 * b13; lo28 += p & 0xFFFFu; hi28 += p >> 16u;
    p = a15 * b14; lo29 += p & 0xFFFFu; hi29 += p >> 16u;
    p = a15 * b15; lo30 += p & 0xFFFFu; hi30 += p >> 16u;
    var t0 = (lo0) + 38u * (lo16 + hi15);
    var t1 = (lo1 + hi0) + 38u * (lo17 + hi16);
    var t2 = (lo2 + hi1) + 38u * (lo18 + hi17);
    var t3 = (lo3 + hi2) + 38u * (lo19 + hi18);
    var t4 = (lo4 + hi3) + 38u * (lo20 + hi19);
    var t5 = (lo5 + hi4) + 38u * (lo21 + hi20);
    var t6 = (lo6 + hi5) + 38u * (lo22 + hi21);
    var t7 = (lo7 + hi6) + 38u * (lo23 + hi22);
    var t8 = (lo8 + hi7) + 38u * (lo24 + hi23);
    var t9 = (lo9 + hi8) + 38u * (lo25 + hi24);
    var t10 = (lo10 + hi9) + 38u * (lo26 + hi25);
    var t11 = (lo11 + hi10) + 38u * (lo27 + hi26);
    var t12 = (lo12 + hi11) + 38u * (lo28 + hi27);
    var t13 = (lo13 + hi12) + 38u * (lo29 + hi28);
    var t14 = (lo14 + hi13) + 38u * (lo30 + hi29);
    var t15 = (lo15 + hi14) + 38u * (hi30);
    t1 += t0 >> 16u; t0 &= 0xFFFFu;
    t2 += t1 >> 16u; t1 &= 0xFFFFu;
    t3 += t2 >> 16u; t2 &= 0xFFFFu;
    t4 += t3 >> 16u; t3 &= 0xFFFFu;
    t5 += t4 >> 16u; t4 &= 0xFFFFu;
    t6 += t5 >> 16u; t5 &= 0xFFFFu;
    t7 += t6 >> 16u; t6 &= 0xFFFFu;
    t8 += t7 >> 16u; t7 &= 0xFFFFu;
    t9 += t8 >> 16u; t8 &= 0xFFFFu;
    t10 += t9 >> 16u; t9 &= 0xFFFFu;
    t11 += t10 >> 16u; t10 &= 0xFFFFu;
    t12 += t11 >> 16u; t11 &= 0xFFFFu;
    t13 += t12 >> 16u; t12 &= 0xFFFFu;
    t14 += t13 >> 16u; t13 &= 0xFFFFu;
    t15 += t14 >> 16u; t14 &= 0xFFFFu;
    var carry_fold = (t15 >> 16u) * 38u; t15 &= 0xFFFFu;
    t0 += carry_fold;
    t1 += t0 >> 16u; t0 &= 0xFFFFu;
    t2 += t1 >> 16u; t1 &= 0xFFFFu;
    t3 += t2 >> 16u; t2 &= 0xFFFFu;
    t4 += t3 >> 16u; t3 &= 0xFFFFu;
    t5 += t4 >> 16u; t4 &= 0xFFFFu;
    t6 += t5 >> 16u; t5 &= 0xFFFFu;
    t7 += t6 >> 16u; t6 &= 0xFFFFu;
    t8 += t7 >> 16u; t7 &= 0xFFFFu;
    t9 += t8 >> 16u; t8 &= 0xFFFFu;
    t10 += t9 >> 16u; t9 &= 0xFFFFu;
    t11 += t10 >> 16u; t10 &= 0xFFFFu;
    t12 += t11 >> 16u; t11 &= 0xFFFFu;
    t13 += t12 >> 16u; t12 &= 0xFFFFu;
    t14 += t13 >> 16u; t13 &= 0xFFFFu;
    t15 += t14 >> 16u; t14 &= 0xFFFFu;
    t0 += (t15 >> 16u) * 38u; t15 &= 0xFFFFu;
    if (t15 == 0xFFFFu) {
        var borrow: i32 = 0;
        let d0 = i32(t0) - 0xffed + borrow; borrow = d0 >> 16u;
        let d1 = i32(t1) - 0xffff + borrow; borrow = d1 >> 16u;
        let d2 = i32(t2) - 0xffff + borrow; borrow = d2 >> 16u;
        let d3 = i32(t3) - 0xffff + borrow; borrow = d3 >> 16u;
        let d4 = i32(t4) - 0xffff + borrow; borrow = d4 >> 16u;
        let d5 = i32(t5) - 0xffff + borrow; borrow = d5 >> 16u;
        let d6 = i32(t6) - 0xffff + borrow; borrow = d6 >> 16u;
        let d7 = i32(t7) - 0xffff + borrow; borrow = d7 >> 16u;
        let d8 = i32(t8) - 0xffff + borrow; borrow = d8 >> 16u;
        let d9 = i32(t9) - 0xffff + borrow; borrow = d9 >> 16u;
        let d10 = i32(t10) - 0xffff + borrow; borrow = d10 >> 16u;
        let d11 = i32(t11) - 0xffff + borrow; borrow = d11 >> 16u;
        let d12 = i32(t12) - 0xffff + borrow; borrow = d12 >> 16u;
        let d13 = i32(t13) - 0xffff + borrow; borrow = d13 >> 16u;
        let d14 = i32(t14) - 0xffff + borrow; borrow = d14 >> 16u;
        let d15 = i32(t15) - 0x7fff + borrow; borrow = d15 >> 16u;
        if (borrow == 0) {
            t0 = u32(d0 & 0xFFFF);
            t1 = u32(d1 & 0xFFFF);
            t2 = u32(d2 & 0xFFFF);
            t3 = u32(d3 & 0xFFFF);
            t4 = u32(d4 & 0xFFFF);
            t5 = u32(d5 & 0xFFFF);
            t6 = u32(d6 & 0xFFFF);
            t7 = u32(d7 & 0xFFFF);
            t8 = u32(d8 & 0xFFFF);
            t9 = u32(d9 & 0xFFFF);
            t10 = u32(d10 & 0xFFFF);
            t11 = u32(d11 & 0xFFFF);
            t12 = u32(d12 & 0xFFFF);
            t13 = u32(d13 & 0xFFFF);
            t14 = u32(d14 & 0xFFFF);
            t15 = u32(d15 & 0xFFFF);
        }
    }
    var r: Fe;
    r[0u] = t0;
    r[1u] = t1;
    r[2u] = t2;
    r[3u] = t3;
    r[4u] = t4;
    r[5u] = t5;
    r[6u] = t6;
    r[7u] = t7;
    r[8u] = t8;
    r[9u] = t9;
    r[10u] = t10;
    r[11u] = t11;
    r[12u] = t12;
    r[13u] = t13;
    r[14u] = t14;
    r[15u] = t15;
    return r;
}

fn fe_canonical(a: Fe) -> Fe {
    var t0 = a[0u];
    var t1 = a[1u];
    var t2 = a[2u];
    var t3 = a[3u];
    var t4 = a[4u];
    var t5 = a[5u];
    var t6 = a[6u];
    var t7 = a[7u];
    var t8 = a[8u];
    var t9 = a[9u];
    var t10 = a[10u];
    var t11 = a[11u];
    var t12 = a[12u];
    var t13 = a[13u];
    var t14 = a[14u];
    var t15 = a[15u];
    t1 += t0 >> 16u; t0 &= 0xFFFFu;
    t2 += t1 >> 16u; t1 &= 0xFFFFu;
    t3 += t2 >> 16u; t2 &= 0xFFFFu;
    t4 += t3 >> 16u; t3 &= 0xFFFFu;
    t5 += t4 >> 16u; t4 &= 0xFFFFu;
    t6 += t5 >> 16u; t5 &= 0xFFFFu;
    t7 += t6 >> 16u; t6 &= 0xFFFFu;
    t8 += t7 >> 16u; t7 &= 0xFFFFu;
    t9 += t8 >> 16u; t8 &= 0xFFFFu;
    t10 += t9 >> 16u; t9 &= 0xFFFFu;
    t11 += t10 >> 16u; t10 &= 0xFFFFu;
    t12 += t11 >> 16u; t11 &= 0xFFFFu;
    t13 += t12 >> 16u; t12 &= 0xFFFFu;
    t14 += t13 >> 16u; t13 &= 0xFFFFu;
    t15 += t14 >> 16u; t14 &= 0xFFFFu;
    var carry_fold = (t15 >> 16u) * 38u; t15 &= 0xFFFFu;
    t0 += carry_fold;
    t1 += t0 >> 16u; t0 &= 0xFFFFu;
    t2 += t1 >> 16u; t1 &= 0xFFFFu;
    t3 += t2 >> 16u; t2 &= 0xFFFFu;
    t4 += t3 >> 16u; t3 &= 0xFFFFu;
    t5 += t4 >> 16u; t4 &= 0xFFFFu;
    t6 += t5 >> 16u; t5 &= 0xFFFFu;
    t7 += t6 >> 16u; t6 &= 0xFFFFu;
    t8 += t7 >> 16u; t7 &= 0xFFFFu;
    t9 += t8 >> 16u; t8 &= 0xFFFFu;
    t10 += t9 >> 16u; t9 &= 0xFFFFu;
    t11 += t10 >> 16u; t10 &= 0xFFFFu;
    t12 += t11 >> 16u; t11 &= 0xFFFFu;
    t13 += t12 >> 16u; t12 &= 0xFFFFu;
    t14 += t13 >> 16u; t13 &= 0xFFFFu;
    t15 += t14 >> 16u; t14 &= 0xFFFFu;
    t0 += (t15 >> 16u) * 38u; t15 &= 0xFFFFu;
    if (t15 == 0xFFFFu) {
        var borrow: i32 = 0;
        let d0 = i32(t0) - 0xffed + borrow; borrow = d0 >> 16u;
        let d1 = i32(t1) - 0xffff + borrow; borrow = d1 >> 16u;
        let d2 = i32(t2) - 0xffff + borrow; borrow = d2 >> 16u;
        let d3 = i32(t3) - 0xffff + borrow; borrow = d3 >> 16u;
        let d4 = i32(t4) - 0xffff + borrow; borrow = d4 >> 16u;
        let d5 = i32(t5) - 0xffff + borrow; borrow = d5 >> 16u;
        let d6 = i32(t6) - 0xffff + borrow; borrow = d6 >> 16u;
        let d7 = i32(t7) - 0xffff + borrow; borrow = d7 >> 16u;
        let d8 = i32(t8) - 0xffff + borrow; borrow = d8 >> 16u;
        let d9 = i32(t9) - 0xffff + borrow; borrow = d9 >> 16u;
        let d10 = i32(t10) - 0xffff + borrow; borrow = d10 >> 16u;
        let d11 = i32(t11) - 0xffff + borrow; borrow = d11 >> 16u;
        let d12 = i32(t12) - 0xffff + borrow; borrow = d12 >> 16u;
        let d13 = i32(t13) - 0xffff + borrow; borrow = d13 >> 16u;
        let d14 = i32(t14) - 0xffff + borrow; borrow = d14 >> 16u;
        let d15 = i32(t15) - 0x7fff + borrow; borrow = d15 >> 16u;
        if (borrow == 0) {
            t0 = u32(d0 & 0xFFFF);
            t1 = u32(d1 & 0xFFFF);
            t2 = u32(d2 & 0xFFFF);
            t3 = u32(d3 & 0xFFFF);
            t4 = u32(d4 & 0xFFFF);
            t5 = u32(d5 & 0xFFFF);
            t6 = u32(d6 & 0xFFFF);
            t7 = u32(d7 & 0xFFFF);
            t8 = u32(d8 & 0xFFFF);
            t9 = u32(d9 & 0xFFFF);
            t10 = u32(d10 & 0xFFFF);
            t11 = u32(d11 & 0xFFFF);
            t12 = u32(d12 & 0xFFFF);
            t13 = u32(d13 & 0xFFFF);
            t14 = u32(d14 & 0xFFFF);
            t15 = u32(d15 & 0xFFFF);
        }
    }
    {
        var borrow: i32 = 0;
        let d0 = i32(t0) - 0xffed + borrow; borrow = d0 >> 16u;
        let d1 = i32(t1) - 0xffff + borrow; borrow = d1 >> 16u;
        let d2 = i32(t2) - 0xffff + borrow; borrow = d2 >> 16u;
        let d3 = i32(t3) - 0xffff + borrow; borrow = d3 >> 16u;
        let d4 = i32(t4) - 0xffff + borrow; borrow = d4 >> 16u;
        let d5 = i32(t5) - 0xffff + borrow; borrow = d5 >> 16u;
        let d6 = i32(t6) - 0xffff + borrow; borrow = d6 >> 16u;
        let d7 = i32(t7) - 0xffff + borrow; borrow = d7 >> 16u;
        let d8 = i32(t8) - 0xffff + borrow; borrow = d8 >> 16u;
        let d9 = i32(t9) - 0xffff + borrow; borrow = d9 >> 16u;
        let d10 = i32(t10) - 0xffff + borrow; borrow = d10 >> 16u;
        let d11 = i32(t11) - 0xffff + borrow; borrow = d11 >> 16u;
        let d12 = i32(t12) - 0xffff + borrow; borrow = d12 >> 16u;
        let d13 = i32(t13) - 0xffff + borrow; borrow = d13 >> 16u;
        let d14 = i32(t14) - 0xffff + borrow; borrow = d14 >> 16u;
        let d15 = i32(t15) - 0x7fff + borrow; borrow = d15 >> 16u;
        if (borrow == 0) {
            t0 = u32(d0 & 0xFFFF);
            t1 = u32(d1 & 0xFFFF);
            t2 = u32(d2 & 0xFFFF);
            t3 = u32(d3 & 0xFFFF);
            t4 = u32(d4 & 0xFFFF);
            t5 = u32(d5 & 0xFFFF);
            t6 = u32(d6 & 0xFFFF);
            t7 = u32(d7 & 0xFFFF);
            t8 = u32(d8 & 0xFFFF);
            t9 = u32(d9 & 0xFFFF);
            t10 = u32(d10 & 0xFFFF);
            t11 = u32(d11 & 0xFFFF);
            t12 = u32(d12 & 0xFFFF);
            t13 = u32(d13 & 0xFFFF);
            t14 = u32(d14 & 0xFFFF);
            t15 = u32(d15 & 0xFFFF);
        }
    }
    {
        var borrow: i32 = 0;
        let d0 = i32(t0) - 0xffed + borrow; borrow = d0 >> 16u;
        let d1 = i32(t1) - 0xffff + borrow; borrow = d1 >> 16u;
        let d2 = i32(t2) - 0xffff + borrow; borrow = d2 >> 16u;
        let d3 = i32(t3) - 0xffff + borrow; borrow = d3 >> 16u;
        let d4 = i32(t4) - 0xffff + borrow; borrow = d4 >> 16u;
        let d5 = i32(t5) - 0xffff + borrow; borrow = d5 >> 16u;
        let d6 = i32(t6) - 0xffff + borrow; borrow = d6 >> 16u;
        let d7 = i32(t7) - 0xffff + borrow; borrow = d7 >> 16u;
        let d8 = i32(t8) - 0xffff + borrow; borrow = d8 >> 16u;
        let d9 = i32(t9) - 0xffff + borrow; borrow = d9 >> 16u;
        let d10 = i32(t10) - 0xffff + borrow; borrow = d10 >> 16u;
        let d11 = i32(t11) - 0xffff + borrow; borrow = d11 >> 16u;
        let d12 = i32(t12) - 0xffff + borrow; borrow = d12 >> 16u;
        let d13 = i32(t13) - 0xffff + borrow; borrow = d13 >> 16u;
        let d14 = i32(t14) - 0xffff + borrow; borrow = d14 >> 16u;
        let d15 = i32(t15) - 0x7fff + borrow; borrow = d15 >> 16u;
        if (borrow == 0) {
            t0 = u32(d0 & 0xFFFF);
            t1 = u32(d1 & 0xFFFF);
            t2 = u32(d2 & 0xFFFF);
            t3 = u32(d3 & 0xFFFF);
            t4 = u32(d4 & 0xFFFF);
            t5 = u32(d5 & 0xFFFF);
            t6 = u32(d6 & 0xFFFF);
            t7 = u32(d7 & 0xFFFF);
            t8 = u32(d8 & 0xFFFF);
            t9 = u32(d9 & 0xFFFF);
            t10 = u32(d10 & 0xFFFF);
            t11 = u32(d11 & 0xFFFF);
            t12 = u32(d12 & 0xFFFF);
            t13 = u32(d13 & 0xFFFF);
            t14 = u32(d14 & 0xFFFF);
            t15 = u32(d15 & 0xFFFF);
        }
    }
    var r: Fe;
    r[0u] = t0;
    r[1u] = t1;
    r[2u] = t2;
    r[3u] = t3;
    r[4u] = t4;
    r[5u] = t5;
    r[6u] = t6;
    r[7u] = t7;
    r[8u] = t8;
    r[9u] = t9;
    r[10u] = t10;
    r[11u] = t11;
    r[12u] = t12;
    r[13u] = t13;
    r[14u] = t14;
    r[15u] = t15;
    return r;
}

// ---- END GENERATED FIELD OPS ----







fn fe_square(a: Fe) -> Fe {
    return fe_mul(a, a);
}

fn pow2k(z: Fe, k: u32) -> Fe {
    var t = z;
    for (var i = 0u; i < k; i++) {
        t = fe_mul(t, t);
    }
    return t;
}

// z^(p-2) = z^(2^255 - 21)
fn fe_invert(z: Fe) -> Fe {
    let z2 = fe_square(z);
    let z4 = fe_square(z2);
    let z8 = fe_square(z4);
    let z9 = fe_mul(z8, z);
    let z11 = fe_mul(z9, z2);
    let z22 = fe_square(z11);
    let z_5_0 = fe_mul(z22, z9);
    var t = pow2k(z_5_0, 5u);
    let z_10_0 = fe_mul(t, z_5_0);
    t = pow2k(z_10_0, 10u);
    let z_20_0 = fe_mul(t, z_10_0);
    t = pow2k(z_20_0, 20u);
    let z_40_0 = fe_mul(t, z_20_0);
    t = pow2k(z_40_0, 10u);
    let z_50_0 = fe_mul(t, z_10_0);
    t = pow2k(z_50_0, 50u);
    let z_100_0 = fe_mul(t, z_50_0);
    t = pow2k(z_100_0, 100u);
    let z_200_0 = fe_mul(t, z_100_0);
    t = pow2k(z_200_0, 50u);
    let z_250_0 = fe_mul(t, z_50_0);
    t = pow2k(z_250_0, 5u);
    return fe_mul(t, z11);
}


// ---------------------------------------------------------------------------
// Point arithmetic (twisted Edwards, a = -1)
// ---------------------------------------------------------------------------

struct ExtP {
    x: Fe,
    y: Fe,
    z: Fe,
    t: Fe,
}

struct CachedP {
    yplusx: Fe,
    yminusx: Fe,
    z: Fe,
    t2d: Fe,
}

fn ext_identity() -> ExtP {
    var p: ExtP; // zero-initialized
    p.y[0] = 1u;
    p.z[0] = 1u;
    return p;
}

// Unified addition (add-2008-hwcd-3, a = -1); complete.
fn ext_add_cached(p: ExtP, q: CachedP) -> ExtP {
    let a = fe_mul(fe_sub(p.y, p.x), q.yminusx);
    let b = fe_mul(fe_add(p.y, p.x), q.yplusx);
    let c = fe_mul(p.t, q.t2d);
    let zz = fe_mul(p.z, q.z);
    let d = fe_add(zz, zz);
    let e = fe_sub(b, a);
    let f = fe_sub(d, c);
    let g = fe_add(d, c);
    let h = fe_add(b, a);
    var r: ExtP;
    r.x = fe_mul(e, f);
    r.y = fe_mul(g, h);
    r.z = fe_mul(f, g);
    r.t = fe_mul(e, h);
    return r;
}

// Doubling (dbl-2008-hwcd, a = -1).
fn ext_double(p: ExtP) -> ExtP {
    let a = fe_square(p.x);
    let b = fe_square(p.y);
    let zz = fe_square(p.z);
    let c = fe_add(zz, zz);
    var zero: Fe;
    let d = fe_sub(zero, a);
    let xy = fe_add(p.x, p.y);
    let e = fe_sub(fe_sub(fe_square(xy), a), b);
    let g = fe_add(d, b);
    let f = fe_sub(g, c);
    let h = fe_sub(d, b);
    var r: ExtP;
    r.x = fe_mul(e, f);
    r.y = fe_mul(g, h);
    r.z = fe_mul(f, g);
    r.t = fe_mul(e, h);
    return r;
}

// First 4 bytes of the compressed encoding, packed big-endian-first to match
// First 8 bytes of the compressed encoding given the already-affine y (Y/Z),
// as vec2(hi, lo): hi = bytes 0..4, lo = bytes 4..8, each packed big-endian
// (hex-string order). Used by the batch-inversion path, which computes each
// Z^-1 in bulk.
fn prefix64_from_yaffine(y: Fe) -> vec2<u32> {
    let t = fe_canonical(y);
    let b0 = t[0] & 0xFFu;
    let b1 = t[0] >> 8u;
    let b2 = t[1] & 0xFFu;
    let b3 = t[1] >> 8u;
    let b4 = t[2] & 0xFFu;
    let b5 = t[2] >> 8u;
    let b6 = t[3] & 0xFFu;
    let b7 = t[3] >> 8u;
    let hi = (b0 << 24u) | (b1 << 16u) | (b2 << 8u) | b3;
    let lo = (b4 << 24u) | (b5 << 16u) | (b6 << 8u) | b7;
    return vec2<u32>(hi, lo);
}

// ---------------------------------------------------------------------------
// Kernel
//
// Interleaved persistent-walk design: thread t owns candidates
// g = base + j*total_threads + t, and its current point P0 + g*S lives in the
// `state` buffer between dispatches. `init_points` fills the buffer once per
// job; `main` advances every thread by `per_thread` candidates. The host can
// vary `per_thread` per dispatch (to hit a target dispatch duration) without
// disturbing the walk, because each candidate step is always one addition of
// the stride point total_threads*S.
// ---------------------------------------------------------------------------

struct Params {
    p0_yplusx: Fe,
    p0_yminusx: Fe,
    p0_z: Fe,
    p0_t2d: Fe,
    su_yplusx: Fe,
    su_yminusx: Fe,
    su_z: Fe,
    su_t2d: Fe,
    ss_yplusx: Fe,
    ss_yminusx: Fe,
    ss_z: Fe,
    ss_t2d: Fe,
    target_hi: u32,
    target_lo: u32,
    mask_hi: u32,
    mask_lo: u32,
    base_lo: u32,
    base_hi: u32,
    per_thread: u32,
    total_threads: u32,
}

struct Output {
    count: atomic<u32>,
    slots: array<vec2<u32>, 64>,
}

@group(0) @binding(0) var<storage, read> params: Params;
@group(0) @binding(1) var<storage, read_write> out: Output;
@group(0) @binding(2) var<storage, read_write> state: array<ExtP>;

// One-time per job: state[t] = P0 + t * S  (S = 8*B, "su" = S in cached form).
@compute @workgroup_size(64)
fn init_points(@builtin(global_invocation_id) gid: vec3<u32>) {
    let tid = gid.x;
    if (tid >= params.total_threads) {
        return;
    }
    let su = CachedP(params.su_yplusx, params.su_yminusx, params.su_z, params.su_t2d);
    let p0 = CachedP(params.p0_yplusx, params.p0_yminusx, params.p0_z, params.p0_t2d);
    var acc = ext_identity();
    for (var i: i32 = 31; i >= 0; i--) {
        acc = ext_double(acc);
        if (((tid >> u32(i)) & 1u) == 1u) {
            acc = ext_add_cached(acc, su);
        }
    }
    acc = ext_add_cached(acc, p0);
    state[tid] = acc;
}

// Batch-inversion window. A field inversion (~265 muls) dwarfs a point
// addition (~8 muls), so instead of inverting Z once per candidate we gather
// WIN points, invert the product of their Z's once (Montgomery's trick), and
// recover each individual Z^-1 with a couple of muls. per_thread is a multiple
// of WIN (enforced by the host).
const WIN = 8u;

fn record_match(j: u32, tid: u32) {
    // g = base + j*total_threads + tid (64-bit)
    let inc = j * params.total_threads + tid; // bounded < 2^32 by host
    let g_lo = params.base_lo + inc;
    var g_hi = params.base_hi;
    if (g_lo < inc) {
        g_hi += 1u;
    }
    let slot = atomicAdd(&out.count, 1u);
    if (slot < 64u) {
        out.slots[slot] = vec2<u32>(g_lo, g_hi);
    }
}

// Advance every thread by per_thread candidates, checking prefixes.
// "ss" = total_threads * S in cached form (the per-candidate stride).
@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let tid = gid.x;
    if (tid >= params.total_threads) {
        return;
    }
    let ss = CachedP(params.ss_yplusx, params.ss_yminusx, params.ss_z, params.ss_t2d);
    var acc = state[tid];

    var win_y: array<Fe, 8>;   // Y of each windowed point
    var win_z: array<Fe, 8>;   // Z of each windowed point
    var pref: array<Fe, 8>;    // running products of Z: pref[k] = z0*..*zk

    var j = 0u;
    while (j < params.per_thread) {
        // Gather WIN points, stepping acc forward.
        var prod = FE_ONE;
        for (var w = 0u; w < WIN; w++) {
            win_y[w] = acc.y;
            win_z[w] = acc.z;
            prod = fe_mul(prod, acc.z);
            pref[w] = prod;
            acc = ext_add_cached(acc, ss);
        }
        // One inversion for the whole window: inv = (z0*..*z_{WIN-1})^-1.
        var inv = fe_invert(prod);
        // Back-substitute to get each Z^-1, newest first.
        for (var w = WIN; w > 0u; w--) {
            let k = w - 1u;
            var zinv: Fe;
            if (k == 0u) {
                zinv = inv; // 1/z0
            } else {
                zinv = fe_mul(inv, pref[k - 1u]); // inv * (z0..z_{k-1}) = 1/z_k
                inv = fe_mul(inv, win_z[k]);      // strip z_k for the next step
            }
            let pub64 = prefix64_from_yaffine(fe_mul(win_y[k], zinv));
            if ((pub64.x & params.mask_hi) == params.target_hi
                && (pub64.y & params.mask_lo) == params.target_lo) {
                record_match(j + k, tid);
            }
        }
        j += WIN;
    }
    state[tid] = acc;
}
