#!/usr/bin/env python3
"""Generate straight-line WGSL field arithmetic for shader.wgsl.

GPU shader compilers keep arrays with dynamically-indexed accesses in slow
per-thread local memory. The field ops are hot (hundreds of multiplies per
candidate key), so this script emits fully-unrolled scalar versions in which
every index is a literal, letting the compiler keep everything in registers.

The algorithms are identical to server/src/refmath.rs (the tested reference):
16 little-endian limbs of 16 bits in u32s, reduction via 2^256 = 38 (mod p).

Usage: python3 gen_field_wgsl.py > field_ops_generated.wgsl
The output is spliced into shader.wgsl between the GENERATED markers.
"""

L = 16  # limbs


def unpack(dst_prefix, src, n=L):
    return [f"let {dst_prefix}{i} = {src}[{i}u];" for i in range(n)]


def pack(var, prefix, n=L):
    lines = [f"var {var}: Fe;"]
    lines += [f"{var}[{i}u] = {prefix}{i};" for i in range(n)]
    return lines


def propagate(t):
    """Carry-propagate scalars t0..t15 in place; fold 2^256 -> *38; keep the
    limb-15 invariant with a rare conditional subtract of p. Mirrors
    refmath::propagate."""
    out = []
    # first carry chain
    for i in range(L - 1):
        out.append(f"{t}{i + 1} += {t}{i} >> 16u; {t}{i} &= 0xFFFFu;")
    out.append(f"var carry_fold = ({t}{L - 1} >> 16u) * 38u; {t}{L - 1} &= 0xFFFFu;")
    out.append(f"{t}0 += carry_fold;")
    # second carry chain (cheap, branchless; adds zero when no carry)
    for i in range(L - 1):
        out.append(f"{t}{i + 1} += {t}{i} >> 16u; {t}{i} &= 0xFFFFu;")
    # a carry out of limb 15 here means all limbs were 0xFFFF; the wrapped
    # value is tiny, so folding *38 into limb 0 cannot carry again
    out.append(f"{t}0 += ({t}{L - 1} >> 16u) * 38u; {t}{L - 1} &= 0xFFFFu;")
    # keep value < 2^256 - 2^240 so fe_sub's a + 2p - b stays non-negative
    out.append(f"if ({t}{L - 1} == 0xFFFFu) {{")
    out += ["    " + s for s in cond_sub_p(t)]
    out.append("}")
    return out


P_LIMBS = [0xFFED] + [0xFFFF] * 14 + [0x7FFF]
TWO_P = [0xFFDA] + [0xFFFF] * 15


def cond_sub_p(t):
    """Subtract p from scalars t0..t15 if the value is >= p."""
    out = ["var borrow: i32 = 0;"]
    for i in range(L):
        out.append(
            f"let d{i} = i32({t}{i}) - {hex(P_LIMBS[i])} + borrow; borrow = d{i} >> 16u;"
        )
    out.append("if (borrow == 0) {")
    for i in range(L):
        out.append(f"    {t}{i} = u32(d{i} & 0xFFFF);")
    out.append("}")
    return out


def fe_add():
    out = ["fn fe_add(a: Fe, b: Fe) -> Fe {"]
    body = []
    for i in range(L):
        body.append(f"var t{i} = a[{i}u] + b[{i}u];")
    body += propagate("t")
    body += pack("r", "t")
    body.append("return r;")
    out += ["    " + s for s in body]
    out.append("}")
    return out


def fe_sub():
    out = ["fn fe_sub(a: Fe, b: Fe) -> Fe {"]
    body = ["var sc: i32 = 0;"]
    for i in range(L):
        body.append(
            f"let s{i} = i32(a[{i}u]) + {hex(TWO_P[i])} - i32(b[{i}u]) + sc; sc = s{i} >> 16u;"
        )
    for i in range(L):
        body.append(f"var t{i} = u32(s{i} & 0xFFFF);")
    # final signed carry is >= 0 (see refmath); fold *38
    body.append("t0 += u32(sc) * 38u;")
    body += propagate("t")
    body += pack("r", "t")
    body.append("return r;")
    out += ["    " + s for s in body]
    out.append("}")
    return out


def fe_mul():
    out = ["fn fe_mul(a: Fe, b: Fe) -> Fe {"]
    body = []
    body += unpack("a", "a")
    body += unpack("b", "b")
    cols = 2 * L - 1  # 31
    for k in range(cols):
        body.append(f"var lo{k} = 0u; var hi{k} = 0u;")
    body.append("var p: u32;")
    for i in range(L):
        for j in range(L):
            k = i + j
            body.append(f"p = a{i} * b{j}; lo{k} += p & 0xFFFFu; hi{k} += p >> 16u;")
    # u(k) = lo[k] + hi[k-1] (hi shifts up one 16-bit column); u(31) = hi30.
    # t[k] = u(k) + 38 * u(k+16), bounded < 2^27.
    def u(k):
        parts = []
        if k < cols:
            parts.append(f"lo{k}")
        if 0 < k <= cols:
            parts.append(f"hi{k - 1}")
        return " + ".join(parts)

    for k in range(L):
        body.append(f"var t{k} = ({u(k)}) + 38u * ({u(k + 16)});")
    body += propagate("t")
    body += pack("r", "t")
    body.append("return r;")
    out += ["    " + s for s in body]
    out.append("}")
    return out


def fe_canonical():
    out = ["fn fe_canonical(a: Fe) -> Fe {"]
    body = []
    for i in range(L):
        body.append(f"var t{i} = a[{i}u];")
    body += propagate("t")
    # value < 2^256 < 2p + 76: at most two subtractions reach [0, p)
    for _ in range(2):
        body.append("{")
        body += ["    " + s for s in cond_sub_p("t")]
        body.append("}")
    body += pack("r", "t")
    body.append("return r;")
    out += ["    " + s for s in body]
    out.append("}")
    return out


def main():
    print("// ---- GENERATED FIELD OPS (do not edit by hand) ----")
    print("// Produced by server/scripts/gen_field_wgsl.py; same algorithms as")
    print("// server/src/refmath.rs, fully unrolled so every array index is a")
    print("// literal and the compiler can keep all limbs in registers.")
    for fn in (fe_add, fe_sub, fe_mul, fe_canonical):
        print()
        print("\n".join(fn()))
    print()
    print("// ---- END GENERATED FIELD OPS ----")


if __name__ == "__main__":
    main()
