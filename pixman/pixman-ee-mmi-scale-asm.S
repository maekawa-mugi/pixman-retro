/* R5900 Emotion Engine: scaled pixel fast paths.
 *
 * ee_mmi_nearest_opaque_quads:
 *   a0=16B dst, a1=16B XRGB source, a2=quad count,
 *   a3=aligned 4-word alpha bit mask. Emits opaque 8888 pixels.
 *
 * ee_mmi_bilinear_quads: one-pass bilinear interpolation, see below.
 *   The caller handles boundary repeat and overlap.
 *
 * Both entry points clobber only caller-saved GPRs. All LQ/SQ are aligned.
 */
    .text
    .set noreorder

    .align 2
    .globl ee_mmi_nearest_opaque_quads
    .ent ee_mmi_nearest_opaque_quads
ee_mmi_nearest_opaque_quads:
    beqz    $a2, 2f
     nop
    lq      $8, 0($a3)
1:
    lq      $9, 0($a1)
    por     $9, $9, $8
    sq      $9, 0($a0)
    addiu   $a0, $a0, 16
    addiu   $a1, $a1, 16
    addiu   $a2, $a2, -1
    bnez    $a2, 1b
     nop
2:
    jr      $ra
     nop
    .end ee_mmi_nearest_opaque_quads

/* Exact four-tap bilinear interpolation, four pixels per block.
 * a0=aligned 8888 output, a1=aligned input, a2=block count,
 * a3=aligned {8 x 0x00ff}. Each 128-byte input block is
 *     tl[4], tr[4], bl[4], br[4]      four 8888 pixels each
 *     wtl[4], wtr[4], wbl[4], wbr[4]  weights, w | w << 16 per pixel
 * The weights are products of Pixman's 7-bit fractions and sum to 16384, so
 * they fit signed halfwords and PMULTH/PMADDH accumulate all four taps in 32
 * bits. (sum >> 14) is the same integer as Pixman's (4 * sum) >> 16.
 */
    .p2align 4
    .globl ee_mmi_bilinear_quads
    .ent ee_mmi_bilinear_quads
ee_mmi_bilinear_quads:
    beqz    $6, 2f
     nop
    lq      $2, 0($7)
    .p2align 4
1:
    lq      $8, 0($5)
    lq      $9, 16($5)
    lq      $10, 32($5)
    lq      $11, 48($5)
    lq      $12, 64($5)
    lq      $13, 80($5)
    lq      $14, 96($5)
    lq      $15, 112($5)
    pand    $24, $8, $2
    psrlh   $8, $8, 8
    pmulth  $0, $24, $12
    pand    $25, $9, $2
    pmaddh  $0, $25, $13
    pand    $24, $10, $2
    pmaddh  $0, $24, $14
    pand    $25, $11, $2
    pmaddh  $0, $25, $15
    psrlh   $9, $9, 8
    psrlh   $10, $10, 8
    psrlh   $11, $11, 8
    pmflo   $24
    pmfhi   $25
    pmulth  $0, $8, $12
    psrlw   $24, $24, 14
    pmaddh  $0, $9, $13
    psrlw   $25, $25, 14
    pmaddh  $0, $10, $14
    ppach   $24, $25, $24
    pmaddh  $0, $11, $15
    addiu   $4, $4, 16
    addiu   $5, $5, 128
    addiu   $6, $6, -1
    pmflo   $8
    pmfhi   $9
    psrlw   $8, $8, 14
    psrlw   $9, $9, 14
    ppach   $8, $9, $8
    psllh   $8, $8, 8
    por     $8, $8, $24
    pexcw   $8, $8
    bnez    $6, 1b
    sq      $8, -16($4)
2:
    jr      $31
     nop
    .end ee_mmi_bilinear_quads
