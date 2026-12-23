/*
 * PlayStation 2 Emotion Engine 128-bit MMI: OVER and 8888 -> 0565.
 * o32 ABI: a0 dst, a1 src, a2 block count, a3 aligned constants.
 * Caller-saved GPRs only. PMULTH writes the EE 128-bit HI/LO pair.
 * Destinations are 16-byte aligned; sources are too, except where noted.
 */
    .text
    .set noreorder

/* Four premultiplied 8888 pixels per 16-byte block.
 *
 * Destination bytes are split into even (B,R) and odd (G,A) halfword lanes,
 * so one inverse-alpha vector, replicated within each pixel, serves both.
 * PNOR + PSRLW + PINTEH yields (255 - alpha) in every halfword.
 *
 * PMULTH products are <= 65025, so PMFHL.LH keeps them exactly.
 * Rounded division by 255, exactly as Pixman:
 *       v = product + 128; v = (v + (v >> 8)) >> 8.
 * The maximum intermediate is 65407, so PADDUH does not saturate.
 * a3 = {8 x 0x00ff, 8 x 0x0080}.
 */
    .p2align 4
    .globl ee_mmi_over_quads
    .ent ee_mmi_over_quads
ee_mmi_over_quads:
    beqz    $6, 2f
     nop
    lq      $2, 0($7)
    lq      $3, 16($7)
    psllh   $7, $2, 8           /* 0xff00 */
    .p2align 4
1:
    lq      $8, 0($5)
    lq      $9, 0($4)
    pnor    $10, $8, $0
    psrlw   $10, $10, 24        /* 255 - alpha */
    pand    $11, $9, $2         /* dst B,R */
    pinteh  $10, $10, $10       /* replicate to both halfwords */
    pmulth  $0, $11, $10
    psrlh   $12, $9, 8          /* dst G,A */
    addiu   $5, $5, 16
    addiu   $6, $6, -1
    pmfhl.lh $11
    pmulth  $0, $12, $10
    padduh  $11, $11, $3
    psrlh   $13, $11, 8
    padduh  $11, $11, $13
    pmfhl.lh $12
    psrlh   $11, $11, 8
    padduh  $12, $12, $3
    psrlh   $13, $12, 8
    padduh  $12, $12, $13
    pand    $12, $12, $7
    por     $11, $11, $12
    paddub  $8, $8, $11
    addiu   $4, $4, 16
    bnez    $6, 1b
    sq      $8, -16($4)
2:
    jr      $31
     nop
    .end ee_mmi_over_quads

/* As ee_mmi_over_quads, for a source with (a1 & 15) != 0. QFSRV joins
 * consecutive aligned quads; every LQ touches a quad that holds at least one
 * requested pixel. Clobbers SA.
 */
    .p2align 4
    .globl ee_mmi_over_quads_unaligned
    .ent ee_mmi_over_quads_unaligned
ee_mmi_over_quads_unaligned:
    beqz    $6, 2f
     nop
    lq      $2, 0($7)
    lq      $3, 16($7)
    psllh   $7, $2, 8
    lq      $14, 0($5)
    mtsab   $5, 0
    .p2align 4
1:
    lq      $15, 16($5)
    lq      $9, 0($4)
    qfsrv   $8, $15, $14
    por     $14, $15, $0
    pnor    $10, $8, $0
    psrlw   $10, $10, 24
    pand    $11, $9, $2
    pinteh  $10, $10, $10
    pmulth  $0, $11, $10
    psrlh   $12, $9, 8
    addiu   $5, $5, 16
    addiu   $6, $6, -1
    pmfhl.lh $11
    pmulth  $0, $12, $10
    padduh  $11, $11, $3
    psrlh   $13, $11, 8
    padduh  $11, $11, $13
    pmfhl.lh $12
    psrlh   $11, $11, 8
    padduh  $12, $12, $3
    psrlh   $13, $12, 8
    padduh  $12, $12, $13
    pand    $12, $12, $7
    por     $11, $11, $12
    paddub  $8, $8, $11
    addiu   $4, $4, 16
    bnez    $6, 1b
    sq      $8, -16($4)
2:
    jr      $31
     nop
    .end ee_mmi_over_quads_unaligned

/* Eight 8888 pixels (32 bytes) -> eight 0565 pixels (16 bytes).
 * PPACH gathers G:B and A:R halfwords, then all eight pixels are packed
 * together: R5G6B5 = ((p >> 8)&0xf800) | ((p >> 5)&0x07e0) | ((p >> 3)&0x1f).
 * Correct for the matching RGB or BGR channel order.
 * a3 = {4 x 0x0000f800}.
 */
    .p2align 4
    .globl ee_mmi_8888_to_0565_quads
    .ent ee_mmi_8888_to_0565_quads
ee_mmi_8888_to_0565_quads:
    beqz    $6, 2f
     nop
    lq      $2, 0($7)           /* 4 x 0x0000f800 (existing convert_masks) */
    pinteh  $2, $2, $2
    .p2align 4
1:
    lq      $8, 0($5)
    lq      $9, 16($5)
    addiu   $4, $4, 16
    addiu   $5, $5, 32
    ppach   $10, $9, $8         /* G:B x8 */
    psrlw   $8, $8, 16
    psrlw   $9, $9, 16
    ppach   $11, $9, $8         /* A:R x8 */
    psllh   $12, $10, 8
    psrlh   $12, $12, 11
    psrlh   $10, $10, 10
    psllh   $10, $10, 5
    psllh   $11, $11, 8
    pand    $11, $11, $2
    por     $10, $10, $12
    por     $10, $10, $11
    addiu   $6, $6, -1
    bnez    $6, 1b
    sq      $10, -16($4)
2:
    jr      $31
     nop
    .end ee_mmi_8888_to_0565_quads

/* As ee_mmi_8888_to_0565_quads, for a source with (a1 & 15) != 0.
 * Clobbers SA.
 */
    .p2align 4
    .globl ee_mmi_8888_to_0565_quads_unaligned
    .ent ee_mmi_8888_to_0565_quads_unaligned
ee_mmi_8888_to_0565_quads_unaligned:
    beqz    $6, 2f
     nop
    lq      $2, 0($7)           /* 4 x 0x0000f800 (existing convert_masks) */
    pinteh  $2, $2, $2
    lq      $24, 0($5)
    mtsab   $5, 0
    .p2align 4
1:
    lq      $25, 16($5)
    qfsrv   $8, $25, $24
    lq      $24, 32($5)
    qfsrv   $9, $24, $25
    addiu   $4, $4, 16
    addiu   $5, $5, 32
    ppach   $10, $9, $8         /* G:B x8 */
    psrlw   $8, $8, 16
    psrlw   $9, $9, 16
    ppach   $11, $9, $8         /* A:R x8 */
    psllh   $12, $10, 8
    psrlh   $12, $12, 11
    psrlh   $10, $10, 10
    psllh   $10, $10, 5
    psllh   $11, $11, 8
    pand    $11, $11, $2
    por     $10, $10, $12
    por     $10, $10, $11
    addiu   $6, $6, -1
    bnez    $6, 1b
    sq      $10, -16($4)
2:
    jr      $31
     nop
    .end ee_mmi_8888_to_0565_quads_unaligned
