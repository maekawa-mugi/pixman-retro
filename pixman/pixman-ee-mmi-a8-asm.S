/* PlayStation 2 EE 128-bit MMI: solid + A8 coverage OVER.
 * This object is separate from the general 8888 OVER / component-alpha
 * kernels, so their dispatch and calling conventions remain unchanged.
 */
    .text
    .set noreorder

/* Solid + A8 mask, four pixels per MMI quad.
 * PEXTLB -> PEXTLH replicate each coverage byte within its pixel. Colour and
 * destination are split into even (B,R) and odd (G,A) lanes; the alpha lane
 * of colour x mask directly provides the inverse alpha.
 * a0: aligned destination, a1: arbitrary-aligned A8 mask, a2: quads,
 * a3: aligned 48-byte constants (4 x solid, 8 x 128, 8 x 255).
 * Source/mask aliasing is rejected by the C caller. LWR/LWL read exactly four
 * mask bytes; destination LQ/SQ is always 16-byte aligned. Caller-saved GPRs
 * only.
 */
    .p2align 4
    .globl ee_mmi_over_solid_a8_quads
    .ent ee_mmi_over_solid_a8_quads
ee_mmi_over_solid_a8_quads:
    beqz    $6, 2f
     nop
    lq      $9, 0($7)
    lq      $3, 16($7)
    lq      $2, 32($7)
    psllh   $7, $2, 8
    pand    $8, $9, $2          /* solid B,R */
    psrlh   $9, $9, 8           /* solid G,A */
    .p2align 4
1:
    lwr     $10, 0($5)
    lwl     $10, 3($5)          /* exactly 4 mask bytes, any alignment */
    lq      $14, 0($4)
    pextlb  $10, $0, $10
    pextlh  $10, $10, $10
    pmulth  $0, $8, $10
    pand    $12, $14, $2
    psrlh   $13, $14, 8
    addiu   $5, $5, 4
    addiu   $6, $6, -1
    pmfhl.lh $11
    pmulth  $0, $9, $10
    padduh  $11, $11, $3
    psrlh   $15, $11, 8
    padduh  $11, $11, $15
    pmfhl.lh $14
    psrlh   $11, $11, 8
    padduh  $14, $14, $3
    psrlh   $15, $14, 8
    padduh  $14, $14, $15
    psrlh   $14, $14, 8
    psrlw   $10, $14, 16        /* masked alpha: already computed */
    pinteh  $10, $10, $10
    pxor    $10, $10, $2
    pmulth  $0, $12, $10
    psllh   $14, $14, 8
    por     $11, $11, $14
    addiu   $4, $4, 16
    pmfhl.lh $12
    pmulth  $0, $13, $10
    padduh  $12, $12, $3
    psrlh   $15, $12, 8
    padduh  $12, $12, $15
    pmfhl.lh $13
    psrlh   $12, $12, 8
    padduh  $13, $13, $3
    psrlh   $15, $13, 8
    padduh  $13, $13, $15
    pand    $13, $13, $7
    por     $12, $12, $13
    paddub  $12, $12, $11
    bnez    $6, 1b
    sq      $12, -16($4)
2:
    jr      $31
     nop
    .end ee_mmi_over_solid_a8_quads
