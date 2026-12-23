/* PS2 Emotion Engine: fused premultiplied 8888 -> 565 OVER.
 * Process eight pixels per 16-byte destination quad. a0=aligned dst565,
 * a1=src8888, a2=8-pixel block count, a3=aligned 64-byte constant table:
 *    0x00: 8x 0x001f, 0x10: 8x 0x003f,
 *    0x20: 8x 0x00ff, 0x30: 8x 0x0080.
 *
 * B, G and R are blended as separate planes of eight halfwords, so there is
 * no 8888 intermediate and only three multiplies per eight pixels.
 * Expand 565 to Pixman's exact RGB888 channels by bit replication, blend with
 * rounded /255 and saturated PADDUB, truncate back to 565.
 * Only caller-saved GPRs; PMULTH / PMFHL.LH are paired.
 */
    .text
    .set noreorder

/* Source aligned to 16 bytes.
 */
    .p2align 4
    .globl ee_mmi_over_8888_0565_quads
    .ent ee_mmi_over_8888_0565_quads
ee_mmi_over_8888_0565_quads:
    beqz    $6, 2f
     nop
    lq      $2, 32($7)
    lq      $3, 48($7)
    lq      $7, 16($7)
    .p2align 4
1:
    lq      $8, 0($5)
    lq      $9, 16($5)
    lq      $12, 0($4)
    ppach   $10, $9, $8
    psrlw   $8, $8, 16
    psrlw   $9, $9, 16
    ppach   $11, $9, $8
    pand    $8, $10, $2         /* src B */
    psrlh   $9, $10, 8          /* src G */
    pand    $10, $11, $2        /* src R */
    psrlh   $11, $11, 8
    pxor    $11, $11, $2        /* 255 - A */
    psllh   $13, $12, 11
    psrlh   $14, $13, 8
    psrlh   $13, $13, 13
    por     $13, $13, $14       /* dst B8 */
    pmulth  $0, $13, $11
    psrlh   $14, $12, 5
    pand    $14, $14, $7
    psllh   $15, $14, 2
    pmfhl.lh $13
    psrlh   $14, $14, 4
    por     $14, $14, $15       /* dst G8 */
    pmulth  $0, $14, $11
    psrlh   $15, $12, 11
    psllh   $12, $15, 3
    psrlh   $15, $15, 2
    pmfhl.lh $14
    por     $15, $15, $12       /* dst R8 */
    pmulth  $0, $15, $11
    padduh  $13, $13, $3
    psrlh   $12, $13, 8
    padduh  $13, $13, $12
    pmfhl.lh $15
    psrlh   $13, $13, 8
    padduh  $14, $14, $3
    psrlh   $12, $14, 8
    padduh  $14, $14, $12
    psrlh   $14, $14, 8
    padduh  $15, $15, $3
    psrlh   $12, $15, 8
    padduh  $15, $15, $12
    psrlh   $15, $15, 8
    paddub  $13, $13, $8
    paddub  $14, $14, $9
    paddub  $15, $15, $10
    psrlh   $13, $13, 3
    psrlh   $14, $14, 2
    psllh   $14, $14, 5
    psrlh   $15, $15, 3
    psllh   $15, $15, 11
    por     $13, $13, $14
    por     $13, $13, $15
    addiu   $4, $4, 16
    addiu   $5, $5, 32
    addiu   $6, $6, -1
    bnez    $6, 1b
    sq      $13, -16($4)
2:
    jr      $31
     nop
    .end ee_mmi_over_8888_0565_quads

/* Source with (a1 & 15) != 0, joined by QFSRV. Clobbers SA.
 */
    .p2align 4
    .globl ee_mmi_over_8888_0565_quads_unaligned
    .ent ee_mmi_over_8888_0565_quads_unaligned
ee_mmi_over_8888_0565_quads_unaligned:
    beqz    $6, 2f
     nop
    lq      $2, 32($7)
    lq      $3, 48($7)
    lq      $7, 16($7)
    lq      $24, 0($5)
    mtsab   $5, 0
    .p2align 4
1:
    lq      $25, 16($5)
    qfsrv   $8, $25, $24
    lq      $24, 32($5)
    qfsrv   $9, $24, $25
    lq      $12, 0($4)
    ppach   $10, $9, $8
    psrlw   $8, $8, 16
    psrlw   $9, $9, 16
    ppach   $11, $9, $8
    pand    $8, $10, $2         /* src B */
    psrlh   $9, $10, 8          /* src G */
    pand    $10, $11, $2        /* src R */
    psrlh   $11, $11, 8
    pxor    $11, $11, $2        /* 255 - A */
    psllh   $13, $12, 11
    psrlh   $14, $13, 8
    psrlh   $13, $13, 13
    por     $13, $13, $14       /* dst B8 */
    pmulth  $0, $13, $11
    psrlh   $14, $12, 5
    pand    $14, $14, $7
    psllh   $15, $14, 2
    pmfhl.lh $13
    psrlh   $14, $14, 4
    por     $14, $14, $15       /* dst G8 */
    pmulth  $0, $14, $11
    psrlh   $15, $12, 11
    psllh   $12, $15, 3
    psrlh   $15, $15, 2
    pmfhl.lh $14
    por     $15, $15, $12       /* dst R8 */
    pmulth  $0, $15, $11
    padduh  $13, $13, $3
    psrlh   $12, $13, 8
    padduh  $13, $13, $12
    pmfhl.lh $15
    psrlh   $13, $13, 8
    padduh  $14, $14, $3
    psrlh   $12, $14, 8
    padduh  $14, $14, $12
    psrlh   $14, $14, 8
    padduh  $15, $15, $3
    psrlh   $12, $15, 8
    padduh  $15, $15, $12
    psrlh   $15, $15, 8
    paddub  $13, $13, $8
    paddub  $14, $14, $9
    paddub  $15, $15, $10
    psrlh   $13, $13, 3
    psrlh   $14, $14, 2
    psllh   $14, $14, 5
    psrlh   $15, $15, 3
    psllh   $15, $15, 11
    por     $13, $13, $14
    por     $13, $13, $15
    addiu   $4, $4, 16
    addiu   $5, $5, 32
    addiu   $6, $6, -1
    bnez    $6, 1b
    sq      $13, -16($4)
2:
    jr      $31
     nop
    .end ee_mmi_over_8888_0565_quads_unaligned
