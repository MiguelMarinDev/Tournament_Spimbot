### syscall numbers (every syscall does nothing under tournament rules)
SYSCALL_PRINT_STRING                = 4
SYSCALL_PRINT_CHAR                  = 11
SYSCALL_PRINT_INT                   = 1

### MMIO addresses
VELOCITY                            = 0xffff0010
ANGLE                               = 0xffff0014
ANGLE_CONTROL                       = 0xffff0018
TIMER                               = 0xffff001c

BOT_X                               = 0xffff0020
BOT_Y                               = 0xffff0024
OTHER_X                             = 0xffff00a0
OTHER_Y                             = 0xffff00a4
BASE_LOCATION                       = 0xffff0044
BASE_OTHER_LOCATION                 = 0xffff0048

NUM_PAINT                           = 0xffff0040
SEARCH_FIELD                        = 0xffff00dc
FIELD_MAP_BYTES                     = 0xffff00c0
TRAIL_LENGTH                        = 0xffff00c4
LAST_TRAIL_CANCEL_REASON            = 0xffff00c8
LAST_CLAIMED_TILES                  = 0xffff00cc
SCORES_REQUEST                      = 0xffff1018

REQUEST_PUZZLE                      = 0xffff00d0
AVAIL_PUZZLES                       = 0xffff00b4
CURRENT_PUZZLE                      = 0xffff00b8
SUBMIT_SOLUTION                     = 0xffff00d4

MMIO_STATUS                         = 0xffff204c
PRINT_INT                           = 0xffff0080
PRINT_HEX                           = 0xffff0088
PRINT_FLOAT                         = 0xffff0084

### interrupt acknowledgements and masks
BONK_ACK                            = 0xffff0060
BONK_INT_MASK                       = 0x1000
TIMER_ACK                           = 0xffff006c
TIMER_INT_MASK                      = 0x8000
REQUEST_PUZZLE_ACK                  = 0xffff00e4
REQUEST_PUZZLE_INT_MASK             = 0x0800
TRAIL_CANCELLED_ACK                 = 0xffff00e8
TRAIL_CANCELLED_INT_MASK            = 0x0400
TERRITORY_DISCONNECTED_ACK          = 0xffff00ec
TERRITORY_DISCONNECTED_INT_MASK     = 0x2000

.data
has_bonked:              .byte 0
trail_cancelled:         .byte 0
territory_disconnected:  .byte 0
.align 2
puzzle:                  .space 268
solution:                .space 256
puzzle_received:         .byte 0
.align 2
num_puzzles_requested:   .word 0
.align 2
field_map: .space 900

.text
main:
    li      $t4, TIMER_INT_MASK
    or      $t4, $t4, BONK_INT_MASK
    or      $t4, $t4, REQUEST_PUZZLE_INT_MASK
    or      $t4, $t4, TRAIL_CANCELLED_INT_MASK
    or      $t4, $t4, TERRITORY_DISCONNECTED_INT_MASK
    or      $t4, $t4, 1
    mtc0    $t4, $12

    li      $t1, 0
    sw      $t1, ANGLE
    li      $t1, 1
    sw      $t1, ANGLE_CONTROL
    sw      $zero, VELOCITY

    # YOUR CODE GOES HERE

    jal     brain_init
    # runs in timer interrupt
    lw      $t0, TIMER 
    add     $t0, $t0, 200 
    sw      $t0, TIMER 

loop:
    lw      $t0, num_puzzles_requested
    bge     $t0, 1990, puzzle_limit
    jal     puzzle_chain
    j       loop

puzzle_limit: 
    j       puzzle_limit

puzzle_chain:
    sub     $sp, $sp, 4 
    sw      $ra, 0($sp) 

    la      $t3, puzzle_received
    sb      $zero, 0($t3)               # Puzzle Recieved = false
    la      $t0, puzzle
    sw      $t0, REQUEST_PUZZLE

    la      $t5, num_puzzles_requested  # int puzzle_num = num_puzzles_requested;
                                        # num_puzzles_requested++;
    lw      $t1, 0($t5)    
    addi    $t2, $t1, 1
    sw      $t2, 0($t5)

not_recieved:
    lb      $t2, 0($t3)
    beq     $t2, $zero, not_recieved 

    move    $a0, $t1
    jal     solve_puzzle

    lw      $ra, 0($sp) 
    add     $sp, $sp, 4

    jr      $ra


solve_puzzle:
    sub     $sp, $sp, 8
    sw      $ra, 0($sp)
    sw      $s0, 4($sp)

    move    $s0, $a0

    la      $t0, puzzle
    lw      $t1, 0($t0)                 # $t1 = num_rows
    lw      $t2, 4($t0)                 # $t2 = num_cols
    la      $t0, solution
    move    $a0, $t1
    move    $a1, $t2
    move    $a2, $t0
    jal     zero_board

    la      $t0, puzzle
    la      $t1, solution
    move    $a0, $t0
    move    $a1, $t1
    li      $a2, 0
    li      $a3, 0
    jal     solve

submit_puzzle:
    move    $t0, $v0

    sw      $s0, CURRENT_PUZZLE

    la      $t1, solution
    sw      $t1, SUBMIT_SOLUTION

    lw      $t1, MMIO_STATUS
    seq     $t1, $t1, $zero
    and     $v0, $t0, $t1

    lw      $ra, 0($sp)
    lw      $s0, 4($sp)
    add     $sp, $sp, 8

    jr      $ra

### Will need to be changed later to match code and requirments
### interrupt handler
.kdata
chunk_ih:                .space 40
non_intrpt_str:          .asciiz "Non-interrupt exception\n"
unhandled_str:           .asciiz "Unhandled interrupt type\n"
.ktext 0x80000180
interrupt_handler:
# $k1 holds the interrupted $at until return.
.set noat
    move    $k1, $at
.set at
    la      $k0, chunk_ih
    sw      $a0, 0($k0)
    sw      $v0, 4($k0)
    sw      $t0, 8($k0)
    sw      $t1, 12($k0)
    sw      $t2, 16($k0)
    sw      $t3, 20($k0)
    sw      $t4, 24($k0)
    sw      $t5, 28($k0)

    mfhi    $t0
    sw      $t0, 32($k0)
    mflo    $t0
    sw      $t0, 36($k0)

    mfc0    $k0, $13
    srl     $a0, $k0, 2
    and     $a0, $a0, 0xf
    bne     $a0, 0, non_intrpt

interrupt_dispatch:
    mfc0    $k0, $13
    beq     $k0, 0, done

    and     $a0, $k0, BONK_INT_MASK
    bne     $a0, 0, bonk_interrupt

    and     $a0, $k0, TIMER_INT_MASK
    bne     $a0, 0, timer_interrupt

    and     $a0, $k0, REQUEST_PUZZLE_INT_MASK
    bne     $a0, 0, request_puzzle_interrupt

    and     $a0, $k0, TRAIL_CANCELLED_INT_MASK
    bne     $a0, 0, trail_cancelled_interrupt

    and     $a0, $k0, TERRITORY_DISCONNECTED_INT_MASK
    bne     $a0, 0, territory_disconnected_interrupt

    li      $v0, SYSCALL_PRINT_STRING
    la      $a0, unhandled_str
    syscall
    j       done

bonk_interrupt:
    sw      $0, BONK_ACK
    li      $t0, 1
    sb      $t0, has_bonked
    j       interrupt_dispatch

timer_interrupt:
    sw      $0, TIMER_ACK
    j       interrupt_dispatch

request_puzzle_interrupt:
    sw      $0, REQUEST_PUZZLE_ACK
    li      $t0, 1
    sb      $t0, puzzle_received
    j       interrupt_dispatch

trail_cancelled_interrupt:
    sw      $0, TRAIL_CANCELLED_ACK
    li      $t0, 1
    sb      $t0, trail_cancelled
    j       interrupt_dispatch

territory_disconnected_interrupt:
    sw      $0, TERRITORY_DISCONNECTED_ACK
    li      $t0, 1
    sb      $t0, territory_disconnected
    j       interrupt_dispatch

non_intrpt:
    li      $v0, SYSCALL_PRINT_STRING
    la      $a0, non_intrpt_str
    syscall

done:
    la      $k0, chunk_ih

    lw      $t0, 32($k0)
    mthi    $t0
    lw      $t0, 36($k0)
    mtlo    $t0

    lw      $a0, 0($k0)
    lw      $v0, 4($k0)
    lw      $t0, 8($k0)
    lw      $t1, 12($k0)
    lw      $t2, 16($k0)
    lw      $t3, 20($k0)
    lw      $t4, 24($k0)
    lw      $t5, 28($k0)

.set noat
    move    $at, $k1
.set at
    eret

### puzzle solver
.text

# Old zero board
#zero_board:
#    li      $t0, 0

#row_loop:
#    bge     $t0, $a0, zero_done
#    li      $t1, 0

#col_loop:
#    bge     $t1, $a1, next_row_zero

#    mul     $t2, $t0, $a1
#    add     $t2, $t2, $t1
#    add     $t3, $a2, $t2
#    sb      $zero, 0($t3)

#    addi    $t1, $t1, 1
#    j       col_loop

#next_row_zero:
#    addi    $t0, $t0, 1
#    j       row_loop

#zero_done:
#    jr      $ra

# zero_board($a0 rows, $a1 columns, $a2 solution).
# new zero board by overwritting using words miguel

zero_board:
    mul     $t0, $a0, $a1          # total bytes = rows * cols
    blez    $t0, zero_done  

    move    $t1, $a2               # t1 = solution
    srl     $t2, $t0, 2            # word_count = total / 4
    beqz    $t2, zero_tail         # if the puzzle doesn't even make up a byte then zero out the trailing entries

zero_words:
    sw      $zero, 0($t1)          # reset to zeros for every full word
    addiu   $t1, $t1, 4
    addiu   $t2, $t2, -1
    bgtz    $t2, zero_words

zero_tail:                         # check if there are any trailing entries that don't fit into a byte
    andi    $t2, $t0, 3            # rem_bytes = total % 4
    beqz    $t2, zero_done         

zero_bytes:                        # if there are trailing entries then zero them out
    sb      $zero, 0($t1)           
    addiu   $t1, $t1, 1
    addiu   $t2, $t2, -1
    bgtz    $t2, zero_bytes

zero_done:
    jr      $ra

# board_done($a0 rows, $a1 columns, $a2 board): $v0 = all zero.
board_done:
    li      $t0, 0

row_loop_board_done:
    bge     $t0, $a0, all_zero
    li      $t1, 0

col_loop_board_done:
    bge     $t1, $a1, next_row

    mul     $t2, $t0, $a1
    add     $t2, $t2, $t1
    add     $t3, $a2, $t2

    lbu     $t4, 0($t3)
    bne     $t4, $0, found_nonzero

    addi    $t1, $t1, 1
    j       col_loop_board_done

next_row:
    addi    $t0, $t0, 1
    j       row_loop_board_done

found_nonzero:
    li      $v0, 0
    jr      $ra

all_zero:
    li      $v0, 1
    jr      $ra

# old toggle_light($a0 row, $a1 column, $a2 puzzle, $a3 actions).
#toggle_light:
#    lw      $t0, 0($a2)
#    lw      $t1, 4($a2)
#    lw      $t2, 8($a2)

#    addiu   $t3, $a2, 12

#    mul     $t4, $a0, $t1
#    addu    $t4, $t4, $a1
#    addu    $t5, $t3, $t4

#    lbu     $t6, 0($t5)
#    addu    $t6, $t6, $a3

#    rem     $t6, $t6, $t2
#    sb      $t6, 0($t5)

#    slt     $t8, $zero, $a0
#   beq     $t8, $zero, skip_up

#    addi    $t9, $a0, -1
#    mul     $t4, $t9, $t1
#    add     $t4, $t4, $a1
#    add     $t5, $t3, $t4

#    lbu     $t6, 0($t5)
#    add     $t6, $t6, $a3
#    rem     $t6, $t6, $t2
#    sb      $t6, 0($t5)

#skip_up:
#    slt     $t8, $zero, $a1
#    beq     $t8, $zero, skip_left

#    addi    $t9, $a1, -1
#    mul     $t4, $a0, $t1
#    add     $t4, $t4, $t9
#    add     $t5, $t3, $t4

#    lbu     $t6, 0($t5)
#    add     $t6, $t6, $a3
#    rem     $t6, $t6, $t2
#    sb      $t6, 0($t5)
#skip_left:
#    addi    $t9, $t0, -1
#    slt     $t8, $a0, $t9
#    beq     $t8, $zero, skip_down

#    addi    $t9, $a0, 1
#    mul     $t4, $t9, $t1
#    add     $t4, $t4, $a1
#    add     $t5, $t3, $t4

#    lbu     $t6, 0($t5)
#    add     $t6, $t6, $a3
#    rem     $t6, $t6, $t2
#    sb      $t6, 0($t5)
#skip_down:
#    addi    $t9, $t1, -1
#    slt     $t8, $a1, $t9
#    beq     $t8, $zero, toggle_done

#    addi    $t9, $a1, 1
#    mul     $t4, $a0, $t1
#    add     $t4, $t4, $t9
#    add     $t5, $t3, $t4

#    lbu     $t6, 0($t5)
#    add     $t6, $t6, $a3
#    rem     $t6, $t6, $t2
#    sb      $t6, 0($t5)

#toggle_done:
#    jr      $ra

# toggle_light($a0 row, $a1 column, $a2 puzzle, $a3 actions).
# toggle light without using remainder instruction and using conditional subtraction miguel

toggle_light:
    lw      $t0, 0($a2)
    lw      $t1, 4($a2)
    lw      $t2, 8($a2)

    addiu   $t3, $a2, 12

    mul     $t4, $a0, $t1
    addu    $t4, $t4, $a1
    addu    $t5, $t3, $t4

    lbu     $t6, 0($t5)
    addu    $t6, $t6, $a3
    blt     $t6, $t2, center_mod
    subu    $t6, $t6, $t2
center_mod:
    sb      $t6, 0($t5)

    slt     $t8, $zero, $a0
    beq     $t8, $zero, skip_up

    subu    $t7, $t5, $t1
    lbu     $t6, 0($t7)
    addu    $t6, $t6, $a3
    blt     $t6, $t2, up_mod
    subu    $t6, $t6, $t2
up_mod:
    sb      $t6, 0($t7)

skip_up:
    slt     $t8, $zero, $a1
    beq     $t8, $zero, skip_left

    lbu     $t6, -1($t5)
    addu    $t6, $t6, $a3
    blt     $t6, $t2, left_mod
    subu    $t6, $t6, $t2
left_mod:
    sb      $t6, -1($t5)

skip_left:
    addiu   $t9, $t0, -1
    slt     $t8, $a0, $t9
    beq     $t8, $zero, skip_down

    addu    $t7, $t5, $t1
    lbu     $t6, 0($t7)
    addu    $t6, $t6, $a3
    blt     $t6, $t2, down_mod
    subu    $t6, $t6, $t2
down_mod:
    sb      $t6, 0($t7)

skip_down:
    addiu   $t9, $t1, -1
    slt     $t8, $a1, $t9
    beq     $t8, $zero, toggle_done

    lbu     $t6, 1($t5)
    addu    $t6, $t6, $a3
    blt     $t6, $t2, right_mod
    subu    $t6, $t6, $t2
right_mod:
    sb      $t6, 1($t5)

toggle_done:
    jr      $ra

# solve($a0 puzzle, $a1 solution, $a2 row, $a3 column): $v0 = success.
# Search the first row, chase lights below it, and undo failed branches.

solve:

    sub     $sp, $sp, 36
    sw      $ra, 0($sp)
    sw      $s0, 4($sp)
    sw      $s1, 8($sp)
    sw      $s2, 12($sp)
    sw      $s3, 16($sp)
    sw      $s4, 20($sp)
    sw      $s5, 24($sp)
    sw      $s6, 28($sp)
    sw      $s7, 32($sp)

    move    $s0, $a0
    move    $s1, $a1
    move    $s2, $a2
    move    $s3, $a3

    lw      $s4, 0($s0)
    lw      $s5, 4($s0)
    lw      $s6, 8($s0)

    sub     $t0, $s5, 1
    bne     $s3, $t0, solve_same_row
    add     $s7, $s2, 1
    j       solve_check_bounds
solve_same_row:
    move    $s7, $s2

solve_check_bounds:
    bge     $s2, $s4, solve_call_board_done
    bge     $s3, $s5, solve_call_board_done
    j       solve_check_row

solve_call_board_done:
    move    $a0, $s4
    move    $a1, $s5
    add     $a2, $s0, 12
    jal     board_done
    j       solve_return

solve_check_row:
    beq     $s2, $0, solve_first_row

    sub     $t0, $s2, 1
    mul     $t0, $t0, $s5
    add     $t0, $t0, $s3
    add     $t1, $s0, 12
    add     $t1, $t1, $t0
    lbu     $t2, 0($t1)
    sub     $t3, $s6, $t2
    rem     $t3, $t3, $s6

    sub     $sp, $sp, 4
    sw      $t3, 0($sp)

    mul     $t0, $s2, $s5
    add     $t0, $t0, $s3
    add     $t1, $s1, $t0
    sb      $t3, 0($t1)

    move    $a0, $s2
    move    $a1, $s3
    move    $a2, $s0
    move    $a3, $t3
    jal     toggle_light

    add     $t0, $s3, 1
    rem     $t0, $t0, $s5
    move    $a0, $s0
    move    $a1, $s1
    move    $a2, $s7
    move    $a3, $t0
    jal     solve

    bne     $v0, $0, solve_row_return_true

    mul     $t0, $s2, $s5
    add     $t0, $t0, $s3
    add     $t1, $s1, $t0
    sb      $0, 0($t1)

    lw      $t3, 0($sp)

    sub     $t4, $s6, $t3
    move    $a0, $s2
    move    $a1, $s3
    move    $a2, $s0
    move    $a3, $t4
    jal     toggle_light

    add     $sp, $sp, 4
    li      $v0, 0
    j       solve_return

solve_row_return_true:
    add     $sp, $sp, 4
    li      $v0, 1
    j       solve_return

solve_first_row:
    li      $t6, 0

    sub     $sp, $sp, 4

solve_loop:
    bge     $t6, $s6, solve_loop_end

    sw      $t6, 0($sp)

    mul     $t0, $s2, $s5
    add     $t0, $t0, $s3
    add     $t1, $s1, $t0
    sb      $t6, 0($t1)

    move    $a0, $s2
    move    $a1, $s3
    move    $a2, $s0
    move    $a3, $t6
    jal     toggle_light

    add     $t0, $s3, 1
    rem     $t0, $t0, $s5
    move    $a0, $s0
    move    $a1, $s1
    move    $a2, $s7
    move    $a3, $t0
    jal     solve

    bne     $v0, $0, solve_loop_return_true

    lw      $t6, 0($sp)

    sub     $t4, $s6, $t6
    move    $a0, $s2
    move    $a1, $s3
    move    $a2, $s0
    move    $a3, $t4
    jal     toggle_light

    mul     $t0, $s2, $s5
    add     $t0, $t0, $s3
    add     $t1, $s1, $t0
    sb      $0, 0($t1)

    lw      $t6, 0($sp)
    add     $t6, $t6, 1
    j       solve_loop

solve_loop_return_true:
    add     $sp, $sp, 4
    li      $v0, 1
    j       solve_return

solve_loop_end:
    add     $sp, $sp, 4
    li      $v0, 0

solve_return:
    lw      $ra, 0($sp)
    lw      $s0, 4($sp)
    lw      $s1, 8($sp)
    lw      $s2, 12($sp)
    lw      $s3, 16($sp)
    lw      $s4, 20($sp)
    lw      $s5, 24($sp)
    lw      $s6, 28($sp)
    lw      $s7, 32($sp)
    add     $sp, $sp, 36
    jr      $ra

# bot settings -> very important -> keep consistant variable names pls 


HUNT        = 1         # smudges enemy trails near us 
MAX_TRAIL   = 40        # longest one loop may use (adjust later if needed) 
MIN_TRAIL   = 14        # most likely needs adjusting
HUNT_MIN    = 5         # enemy trail worth chasing 
HUNT_DIST   = 8         
RISK_DIV    = 48        
CAREFUL     = 0         # 1 = afer smudge -> trails must be shorter than enemy distance
SAFE_GAP    = 2
DEPTH_MAX   = 12 
PAIR_MAX    = 9         # deepest corner strip 
PAIR_STEP   = 1
OVERHEAD    = 6 
PAINT_SPARE = 1         # (Next 4 values will probably need to be adjusted when testing)
WAIT_CYCLES = 20000     # retry delay when spimbot is idle 
WATCH       = 1         # 1 = check for enemy trail while moving 
WATCH_CYCLE = 25000     # cycles between watch checks 
WATCH_ROOM  = 30000     # skip the check when close to a turn  
WATCH_REACH = 12        # enemy trail this close in tiles gets cut (adjust if needed)
OWN_MAX     = 2 
BIG_TRAIL   = 99        # enemy trail this long gets cut even mid loop
SWING       = 1 
SWING_SAFE  = 0 
CALM_AFTER  = 4
SOFT_RISK   = 0         # cost per tile a loop is closer to the enemy than its length
EDGE_BONUS  = 0         # extra tiles for the first loop that reaches a map edge
BASE_RAID   = 1         # 1 = loops may surround the enemy base (cuts all their land off)
RAID_EXTRA  = 20        # extra trail allowed for a loop around the enemy base
RAID_LOSS   = 1         # 1 = also count the enemy land a raid cuts off outside the loop
FAR_HUNT    = 1
FAR_DIST    = 30 
FAR_MIN     = 3 
FAR_RETRY   = 6 
REGROW      = 1
CARE_LOOPS  = 0 
THREAT      = 0         # 1 = cut a loop short when the enemy bot gets near our trail
THREAT_DIST = 7         # enemy this close (tiles) to our trail is a threat
THREAT_MIN  = 4         # only for trails at least this long
BODY        = 1         # 1 = plan around the enemy bot and the tiles next to it
DANGER_LOOP = 2 
DANGER_PAD  = 1
PAINT_SLACK = 2         # a loop may be this many tiles longer than our paint
CARE_CALM   = 0         # 1 = once the enemy hunts us, loops must finish before it can reach them

### Constants 

MARGIN          = 400 
WP_MAX          = 120 
KIND_NONE       = 0 
KIND_LOOP       = 1 
KIND_ESCAPE     = 2 
KIND_HUNT       = 3 
MODE_TRANSIT    = 0 
MODE_ESCAPE     = 1 
MODE_HUNT       = 2 
MODE_ANY        = 3
MODE_FAR        = 4 
MODE_HOME       = 5


## territory planning, jeffrey
read_map:
    la      $t0, field_map
    sw      $t0, SEARCH_FIELD
    jr      $ra

## Variables for x y pos
# $a0 = x (cols)
# $a1 = y (rows)

get_tile:
    mul     $t0, $a1, 30
    add     $t0, $t0, $a0
    la      $t1, field_map
    add     $t0, $t0, $t1
    lbu     $v0, 0($t0)
    jr      $ra

test_map:
    sub     $sp, $sp, 4
    sw      $ra, 0($sp)
    jal     read_map

    lw      $t0, BOT_X
    div     $a0, $t0, 10

    lw      $t1, BOT_Y
    div     $a1, $t1, 10


    jal     is_valid_tile
    sw      $v0, PRINT_HEX

    lw      $ra, 0($sp)
    add     $sp, $sp, 4
    jr      $ra

is_valid_tile:
    sub     $sp, $sp, 4
    sw      $ra, 0($sp)
if:
    bge     $a0, 30, invalid_title
    blt     $a0, $0, invalid_title
    bge     $a1, 30, invalid_title
    blt     $a1, $0, invalid_title

    jal get_tile
    andi    $t0, $v0, 0x23
    andi    $t1, $v0, 0x10

    #checks if its a wall 
    bne     $t1, $0, invalid_title
    
    # checks if its the enemy base
    beq     $t0, 0x22, invalid_title
    li      $v0, 1
    j restore_stack


invalid_title:
    li $v0, 0
    
restore_stack:
    lw     $ra, 0($sp)
    add    $sp, $sp, 4
    jr     $ra

generate_rectangle:
    sub     $sp, $sp, 24
    sw      $ra, 0($sp)
    sw      $s0, 4($sp)
    sw      $s1, 8($sp)
    sw      $s2, 12($sp)
    sw      $s3, 16($sp)
    sw      $s4, 20($sp)

    jal     read_map

    lw      $s0, rx1    # left
    addi    $s1, $s0, 5 # right
    lw      $s2, ry0    # top
    lw      $s3, ry1    # bottom
    move    $s4, $s0

for_generate_rectangle:
    bgt     $s4, $s1, forend_generate_rectangle
    move $a0, $s4
    move $a1, $s2
    jal  is_valid_tile
if_generate_rectangle:
    beq $v0, $0, rectangle_invalid #will implement later
    addi    $s4, $s4, 1
    j       for_generate_rectangle
forend_generate_rectangle:

    move $s4, $s2
for_generate_rectangle2:
    bgt     $s4, $s3, forend_generate_rectangle2
    move $a0, $s1
    move $a1, $s4
    jal  is_valid_tile
if_generate_rectangle2:
    beq $v0, $0, rectangle_invalid #will implement later
    addi    $s4, $s4, 1
    j       for_generate_rectangle2
forend_generate_rectangle2:
    

    move $s4, $s1
for_generate_rectangle3:
    blt     $s4, $s0, forend_generate_rectangle3
    move $a0, $s4
    move $a1, $s3
    jal  is_valid_tile

if_generate_rectangle3:
    beq $v0, $0, rectangle_invalid            #will implement later
    addi    $s4, $s4, -1
    j       for_generate_rectangle3
forend_generate_rectangle3:

    sub     $t0, $s1, $s0
    sub     $t1, $s3, $s2
    mul     $t2, $t0, 2
    add     $t3, $t2, $t1

    lw      $t4, NUM_PAINT
    blt     $t4, $t3, rectangle_invalid

    move    $a0, $s0
    move    $a1, $s2
    jal     get_tile
    andi    $t0, $v0, 0x03
    bne     $t0, 1, rectangle_invalid

    move    $a0, $s0
    move    $a1, $s3
    jal     get_tile

    andi    $t0, $v0, 0x03
    bne     $t0, 1, rectangle_invalid  

    sw      $s0, wp_x
    sw      $s2, wp_y

    sw      $s1, wp_x+4
    sw      $s2, wp_y+4
        
    sw      $s1, wp_x+8
    sw      $s3, wp_y+8

    sw      $s0, wp_x+12
    sw      $s3, wp_y+12

    li      $t0, 4
    sw      $t0, wp_n
    sw      $0, wp_i

    li      $v0, 1
    j       restore_stack2

rectangle_invalid:
    li      $v0, 0

restore_stack2:
    lw      $ra, 0($sp)
    lw      $s0, 4($sp)
    lw      $s1, 8($sp)
    lw      $s2, 12($sp)
    lw      $s3, 16($sp)
    lw      $s4, 20($sp)
    add     $sp, $sp, 24

    jr $ra

### spots enemy trails while driving, then stops to smudge them (hopefully this works) 

.text 
# watch -> if enemy trail is close and we are not deep into our own loop, stop at the next tile 

watch: 
    sub     $sp, $sp, 4
    sw      $ra, 0($sp) 
    lw      $t0, TRAIL_LENGTH
    sw      $t0, own_len 
    lw      $t0, plan_kind 
    beq     $t0, KIND_ESCAPE, wt_ret 
    
    # our tile right now

    lw      $t0, TIMER 
    lw      $t1, seg_t0 
    sub     $t0, $t0, $t1 
    div     $t0, $t0, 1000
    lw      $t1, seg_vx 

    mul     $t1, $t1, $t0 
    lw      $a2, seg_sx 

    add     $a2, $a2, $t1 
    div     $a2, $a2, 10 
    lw      $t1, seg_vy 

    mul     $t1, $t1, $t0 
    lw      $a3, seg_sy 

    add     $a3, $a3, $t1 
    div     $a3, $a3, 10 

    # enemy bot tile -> far away currently 

    li      $a0, -1000 
    li      $a1, -1000 
    lw      $t0, OTHER_X 

    blt     $t0, $zero, wt_scan 
    div     $a0, $t0, 10 
    lw      $t0, OTHER_Y 
    div     $a1, $t0, 10 

# enemy trail size and nearest tile 

wt_scan: 
    la      $t0, field 
    sw      $t0, SEARCH_FIELD
    li      $v0, 0 
    li      $v1, 999 
    li      $t6, 999 
    li      $t9, 0x0c0c0c0c 
    li      $t1, 0 

# if there is four tiles with no trail -> skip 

wt_w: 
    lw      $t3, 0($t0) 
    and     $t3, $t3, $t9 
    bne     $t3, $zero, wt_bytes 
    addi    $t0, $t0, 4 
    addi    $t1, $t1, 4 
    blt     $t1, 900, wt_w 
    j       wt_done

wt_bytes: 
    li      $t8, 4 

wt_b: 
    lbu     $t3, 0($t0) 
    andi    $t3, $t3, 0x0c 
    beq     $t3, $zero, wt_next 
    li      $t2, 30 
    div     $t1, $t2 
    mflo    $t5 
    mfhi    $t4 
    
    beq     $t3, 4, wt_mine 
    bne     $t3, 8, wt_next 
    addi    $v0, $v0, 1 
    sub     $t4, $t4, $a2 
    abs     $t4, $t4 
    sub     $t5, $t5, $a3 
    abs     $t5, $t5 
    add     $t4, $t4, $t5 
    bge     $t4, $v1, wt_next 
    move    $v1, $t4 
    j       wt_next 

wt_mine: 
    sub     $t4, $t4, $a0 
    abs     $t4, $t4 
    sub     $t5, $t5, $a1 
    abs     $t5, $t5 
    add     $t4, $t4, $t5 
    bge     $t4, $t6, wt_next 
    move    $t6, $t4

wt_next: 
    addi    $t0, $t0, 1 
    addi    $t1, $t1, 1 
    addi    $t8, $t8, -1 
    bgtz    $t8, wt_b 
    blt     $t1, 900, wt_w 

wt_done: 
    sw      $v0, w_cnt 
    sw      $v1, w_dmin 
    sw      $t6, threat_d 
    
    li      $t0, THREAT 
    beq     $t0, $zero, wt_hunts 
    lw      $t0, plan_kind 
    bne     $t0, KIND_LOOP, wt_hunts 
    
    lw      $t0, own_len 
    blt     $t0, THREAT_MIN, wt_hunts 
    bgt     $t6, THREAT_DIST, wt_hunts 

    # Tiles left on our path 

    lw      $t0, wp_i 
    lw      $t1, wp_n 
    sll     $t2, $t0, 2 
    lw      $t3, wp_x($t2) 
    lw      $t4, wp_y($t2) 
    sub     $t5, $t3, $a2 
    abs     $t5, $t5 
    sub     $t7, $t4, $a3 
    abs     $t7, $t7 
    add     $t8, $t5, $t7 

wt_left:
    addi    $t0, $t0, 1 
    bge     $t0, $t1, wt_left_done 
    sll     $t2, $t0, 2 
    lw      $t5, wp_x($t2) 
    lw      $t7, wp_y($t2) 
    sub     $t9, $t5, $t3 
    abs     $t9, $t9 
    add     $t8, $t8, $t9 
    sub     $t9, $t7, $t4 
    abs     $t9, $t9 
    add     $t8, $t8, $t9 
    
    move    $t3, $t5 
    move    $t4, $t7 
    j       wt_left 

wt_left_done: 
    lw      $t6, threat_d 
    ble     $t8, $t6, wt_hunts 
    jal     stop_next 
    j       wt_ret 

wt_hunts: 
    lw      $t0, watch_now 
    beq     $t0, $zero, wt_ret 
    lw      $v0, w_cnt 
    lw      $v1, w_dmin
    lw      $t0, plan_kind 
    bne     $t0, KIND_HUNT, wt_cut 

    bne     $v0, $zero, wt_ret 
    jal     stop_next
    j       wt_ret 

wt_cut: 
    beq     $v0, $zero, wt_clear 
    blt     $v0, HUNT_MIN, wt_far 
    bgt     $v1, WATCH_REACH, wt_far 

    # mid loop (only) for big enemy trail 

    lw      $t0, own_len 
    ble     $t0, OWN_MAX, wt_go 
    blt     $v0, BIG_TRAIL, wt_ret 
    j       wt_go 

# wt_far -> this is for any far trails 

wt_far: 
    li      $t0, FAR_HUNT 
    beq     $t0, $zero, wt_ret 
    blt     $v0, FAR_MIN, wt_ret 
    bgt     $v1, FAR_DIST, wt_ret 
    lw      $t0, own_len 
    bne     $t0, $zero, wt_ret 
    lw      $t0, far_block 
    blt     $v0, $t0, wt_ret 

wt_go: 
    jal     stop_next 
    li      $t0, 1 
    sw      $t0, hunt_boost 
    j       wt_ret 

wt_clear: 
    sw      $zero, far_block 

wt_ret: 
    lw      $ra, 0($sp) 
    add     $sp, $sp, 4 
    jr      $ra

# stop_next -> end the path at the next tile center that we reach 

stop_next: 
    lw      $t0, TIMER 
    addi    $t0, $t0, 1000 
    lw      $t1, seg_t0
    sub     $t2, $t0, $t1 
    div     $t2, $t2, 10000 
    addi    $t2, $t2, 1 
    mul     $t3, $t2, 10000 
    add     $t3, $t3, $t1 
    lw      $t4, wp_i 

    addi    $t5, $t4, 1 
    sw      $t5, wp_n 
    lw      $t5, seg_arr 

    bge     $t3, $t5, sn_keep 
    sw      $t3, seg_arr 

    mul     $t6, $t2, 10 
    lw      $t7, seg_vx 
    mul     $t7, $t7, $t6 
    lw      $t8, seg_sx 

    add     $t8, $t8, $t7 
    sw      $t8, cur_x 
    div     $t8, $t8, 10 
    lw      $t7, seg_vy 
    mul     $t7, $t7, $t6 
    lw      $t9, seg_sy 
    add     $t9, $t9, $t7 
    sw      $t9, cur_y 

    div     $t9, $t9, 10 
    sll     $t4, $t4, 2
    sw      $t8, wp_x($t4) 
    sw      $t9, wp_y($t4) 

sn_keep: 
    sw $zero, plan_kind 
    jr $ra 

path_done: 
    lw      $t0, plan_kind 
    bne     $t0, KIND_LOOP, pd_clear 
    lw      $t1, TRAIL_LENGTH
    bne     $t1, $zero, pd_clear 
    lw      $t1, careful 
    blez    $t1, pd_care
    addi    $t1, $t1, -1 
    sw      $t1, careful

pd_care: 
    lw      $t1, danger_n 
    blez    $t1, pd_danger 
    addi    $t1, $t1, -1 
    sw      $t1, danger_n 

pd_danger:
    lw      $t1, plan_full
    beq     $t1, $zero, pd_grow

    # loop becomes our new rectangle

    lw      $t1, plan_x0
    sw      $t1, rx0
    lw      $t1, plan_y0
    sw      $t1, ry0
    lw      $t1, plan_x1
    sw      $t1, rx1
    lw      $t1, plan_y1
    sw      $t1, ry1
pd_grow:
    lw      $t1, max_trail
    addi    $t1, $t1, 2
    ble     $t1, MAX_TRAIL, pd_keep
    li      $t1, MAX_TRAIL
pd_keep:
    sw      $t1, max_trail
pd_clear:
    sw      $zero, plan_kind
    jr      $ra

.text 
# Code to run before movement
brain_init: 
    lw      $t0, BASE_LOCATION 
    srl     $t1, $t0, 16 
    andi    $t2, $t0, 0xffff
    sw      $t1, cur_x 
    sw      $t2, cur_y 
    div     $t1, $t1, 10 
    div     $t2, $t2, 10 
    sw      $t1, base_tx 
    sw      $t2, base_ty
    sub     $t3, $t1, 1 
    sw      $t3, rx0 

    add     $t3, $t1, 1 
    sw      $t3, rx1 

    sub     $t3, $t2, 1 
    sw      $t3, ry0

    add     $t3, $t2, 1
    sw      $t3, ry1 

    lw      $t0, BASE_OTHER_LOCATION
    srl     $t1, $t0, 16 
    andi    $t2, $t0, 0xffff
    div     $t1, $t1, 10 
    div     $t2, $t2, 10 
    sw      $t1, obase_tx 
    sw      $t2, obase_ty  

    li      $t0, 1 
    sw      $t0, synced 
    sw      $zero, drive_on 
    sw      $zero, plan_kind 
    li      $t0, MAX_TRAIL 
    sw      $t0, max_trail 
    li      $t0, WAIT_CYCLES

    sw      $t0, wait_now 
    li      $t0, WATCH 
    sw      $t0, watch_now 
    li      $t0, SWING 
    sw      $t0, swing_now 
    li      $t0, 0 

bi_ct: 
    andi    $t1, $t0, 3 
    li      $t2, 0 
    beq     $t1, 1, bi_ct_set 
    andi    $t3, $t0, 0x10 
    bne     $t3, $zero, bi_ct_set
    andi    $t3, $t0, 0x23
    beq     $t3, 0x22, bi_ct_set
    li      $t2, 1 
    bne     $t1, 2, bi_ct_set
    li      $t2, 1025

bi_ct_set: 
    sll     $t3, $t0, 2
    sw      $t2, ctab($t3)

    # path search: is this byte blocked in each mode

    la      $t4, modetab
    add     $t4, $t4, $t0
    andi    $t3, $t0, 0x0c
    
    sne     $t5, $t1, 1
    sb      $t5, 0($t4)
    
    sb      $zero, 256($t4)
    sb      $zero, 768($t4)
    
    seq     $t5, $t3, 4
    sb      $t5, 512($t4)
    sb      $t5, 1280($t4)

    # far -> our land or the enemy trail

    li      $t5, 0
    beq     $t1, 1, bi_far
    beq     $t3, 8, bi_far
    li      $t5, 1

bi_far:
    sb      $t5, 1024($t4)
    addi    $t0, $t0, 1
    blt     $t0, 256, bi_ct

    # the padded path map starts all blocked

    la      $t0, ppas
    li      $t1, 1
    li      $t2, 0

bi_pp: 
    sb      $t1, 0($t0) 
    addi    $t0, $t0, 1 
    addi    $t2, $t2, 1 
    blt     $t2, 1024, bi_pp 
    jr      $ra 

# awesome name am i right T_T 
brain_timer:
    sub     $sp, $sp, 4 
    sw      $ra, 0($sp) 
    lw      $t0, drive_on 
    beq     $t0, $zero, bt_plan 
    jal     steer_step 
    j       bt_ret 

bt_plan:
    jal     brain_plan 

bt_ret: 
    lw      $ra, 0($sp) 
    add     $sp, $sp, 4
    jr      $ra 

brain_cancel: 
    lw      $t3, VELOCITY
    sw      $zero, VELOCITY
    sw      $zero, drive_on
    sw      $zero, plan_kind 

    seq     $t0, $t3, $zero
    sw      $t0, synced
    lw      $t0, BASE_LOCATION 
    srl     $t1, $t0, 16 
    andi    $t2, $t0, 0xffff
    sw      $t1, cur_x 
    sw      $t2, cur_y 
    lw      $t0, LAST_TRAIL_CANCEL_REASON
    beq     $t0, 3, bc_shrink 
    beq     $t0, 4, bc_shrink
    j       bc_timer

bc_shrink: 
    lw      $t1, OTHER_X
    blt     $t1, $zero, bc_nod 
    lw      $t2, danger_i 
    addi    $t3, $t2, 4
    andi    $t3, $t3, 12
    sw      $t3, danger_i
    div     $t1, $t1, 10 
    sw      $t1, danger_x($t2) 
    lw      $t1, OTHER_Y
    div     $t1, $t1, 10
    sw      $t1, danger_y($t2) 
    li      $t1, DANGER_LOOP 
    sw      $t1, danger_n 

bc_nod: 
    li      $t1, CARE_LOOPS 
    sw      $t1, careful 
    bne     $t0, 3, bc_size 
    lw      $t1, smudges 
    addi    $t1, $t1, 1 
    sw      $t1, smudges 
    blt     $t1, CALM_AFTER, bc_size 
    sw      $zero, watch_now 
    sw      $zero, swing_now 
    li      $t1, CARE_CALM
    beq     $t1, $zero, bc_size 
    li      $t1, 1000 
    sw      $t1, careful 

bc_size: 
    lw      $t1, max_trail
    mul     $t1, $t1, 3 
    div     $t1, $t1, 4 
    bge     $t1, MIN_TRAIL, bc_keep 
    li      $t1, MIN_TRAIL 

bc_keep: 
    sw      $t1, max_trail 

bc_timer: 
    lw      $t0, TIMER 
    add     $t0, $t0, 100 
    sw      $t0, TIMER 
    jr      $ra 

brain_bonk:
    lw      $t0, drive_on
    beq     $t0, $zero, bb_ret
    
    lw      $t0, VELOCITY
    bne     $t0, $zero, bb_ret
    sw      $zero, VELOCITY
    sw      $zero, drive_on
    
    lw      $t0, synced
    beq     $t0, $zero, bb_desync
    lw      $t0, OTHER_X
    blt     $t0, $zero, bb_wall
    lw      $t1, BOT_X
    sub     $t0, $t0, $t1
    abs     $t0, $t0
    lw      $t1, OTHER_Y
    lw      $t2, BOT_Y
    sub     $t1, $t1, $t2
    abs     $t1, $t1
    add     $t0, $t0, $t1
    blt     $t0, 20, bb_desync

bb_wall:
    lw      $t0, wall_bonks
    addi    $t0, $t0, 1
    sw      $t0, wall_bonks
    blt     $t0, 2, bb_desync
    li      $t0, 1
    sw      $t0, halo_always

bb_desync:
    sw      $zero, synced
    lw      $t0, TIMER
    add     $t0, $t0, 3000
    sw      $t0, TIMER

bb_ret:
    jr      $ra

### steering / movement 
.text 
steer_start: 
    sub     $sp, $sp, 4 
    sw      $ra, 0($sp) 
    sw      $zero, wp_i 
    lw      $t0, synced 
    bne     $t0, $zero, st_go 
    lw      $t0, BOT_X 
    sw      $t0, cur_x 
    lw      $t0, BOT_Y 
    sw      $t0, cur_y 

st_go: 
    lw      $a0, TIMER 
    add     $a0, $a0, 300          # open to change
    li      $a1, 0 
    jal     steer_go 

    lw      $ra, 0($sp) 
    add     $sp, $sp, 4 
    jr      $ra 

steer_step: 
    sub     $sp, $sp, 4 
    sw      $ra, 0($sp) 
    lw      $t0, TIMER 
    lw      $t1, seg_arr 
    sub     $t2, $t1, MARGIN 
    sub     $t1, $t2, 200         # open to change 
    bge     $t0, $t1, ss_turn 
    lw      $t0, watch_now 
    ori     $t0, $t0, THREAT 
    beq     $t0, $zero, ss_rearm 
    jal     watch 

ss_rearm: 
    jal     arm_timer 
    j       ss_ret 

ss_turn: 
    lw      $a0, seg_arr 
    li      $a1, 1 
    jal     steer_go 
    bne     $v0, $zero, ss_ret 

    jal     path_done   

    jal     brain_plan 

ss_ret: 
    lw      $ra, 0($sp) 
    add     $sp, $sp, 4 
    jr      $ra

steer_go:
    sub     $sp, $sp, 12
    sw      $ra, 0($sp)
    sw      $s0, 4($sp)
    sw      $s1, 8($sp)
    move    $s0, $a0
    move    $s1, $a1

sg_loop:
    lw      $t0, wp_i
    lw      $t1, wp_n
    bge     $t0, $t1, sg_end

    sll     $t2, $t0, 2
    lw      $t3, wp_x($t2)
    lw      $t4, wp_y($t2)
    mul     $t3, $t3, 10
    addi    $t3, $t3, 5
    mul     $t4, $t4, 10
    addi    $t4, $t4, 5
    lw      $t5, cur_x
    lw      $t6, cur_y
    sub     $t7, $t3, $t5
    sub     $t9, $t4, $t6
    abs     $a2, $t7
    abs     $a3, $t9
    add     $t0, $a2, $a3
    bne     $t0, $zero, sg_axis

    lw      $t0, wp_i
    addi    $t0, $t0, 1
    sw      $t0, wp_i
    j       sg_loop

sg_axis:
    # bigger offset first
    bge     $a2, $a3, sg_x
    move    $t7, $t9
    j       sg_y

sg_x:
    sw      $t5, seg_sx
    sw      $t6, seg_sy
    sw      $zero, seg_vy
    sw      $t3, cur_x
    li      $t8, 0
    li      $t9, 1
    bgt     $t7, $zero, sg_xd

    li      $t8, 180
    li      $t9, -1
    sub     $t7, $zero, $t7

sg_xd:
    sw      $t9, seg_vx
    j       sg_go

sg_y:
    sw      $t5, seg_sx
    sw      $t6, seg_sy
    sw      $zero, seg_vx
    sw      $t4, cur_y
    li      $t8, 90
    li      $t9, 1
    bgt     $t7, $zero, sg_yd

    li      $t8, 270
    li      $t9, -1
    sub     $t7, $zero, $t7

sg_yd:
    sw      $t9, seg_vy

sg_go:
    sw      $t7, seg_len
    sw      $t8, ANGLE
    beq     $s1, $zero, sg_start

    # turn on the exact cycle -> likely to change

    move    $a0, $s0
    li      $a1, 1
    li      $a2, ANGLE_CONTROL
    jal     exact_store
    j       sg_sched

sg_start:
    li      $t0, 1
    sw      $t0, ANGLE_CONTROL
    move    $a0, $s0
    li      $a1, 10
    li      $a2, VELOCITY
    jal     exact_store

sg_sched:
    sw      $s0, seg_t0
    lw      $t7, seg_len
    mul     $t7, $t7, 1000
    add     $t0, $s0, $t7
    sw      $t0, seg_arr

    jal     arm_timer
    li      $t0, 1
    sw      $t0, drive_on
    li      $v0, 1
    j       sg_ret

sg_end:
    beq     $s1, $zero, sg_still
    move    $a0, $s0
    li      $a1, 0
    li      $a2, VELOCITY
    jal     exact_store

sg_still:
    sw      $zero, drive_on
    li      $v0, 0

sg_ret:
    lw      $ra, 0($sp)
    lw      $s0, 4($sp)
    lw      $s1, 8($sp)
    add     $sp, $sp, 12
    jr      $ra

# exact_store -> $a0 cycle, $a1 value, $a2 address
exact_store:
    lui     $t6, 0xffff

es_spin:
    lw      $t0, 0x1c($t6)
    subu    $t1, $a0, $t0
    slti    $t3, $t1, 70
    beq     $t3, $zero, es_spin
    slti    $t3, $t1, 12
    bne     $t3, $zero, es_late

    andi    $t3, $t1, 1
    addi    $t1, $t1, -10
    srl     $t1, $t1, 1
    beq     $t3, $zero, es_wait
    nop

# each loop burns 2 cycles
es_wait:
    addi    $t1, $t1, -1
    bne     $t1, $zero, es_wait
    sw      $a1, 0($a2)
    jr      $ra

es_late:
    sw      $a1, 0($a2)
    sw      $zero, synced
    jr      $ra

arm_timer:
    lw      $t0, seg_arr
    sub     $t0, $t0, MARGIN
    lw      $t1, watch_now
    ori     $t1, $t1, THREAT
    beq     $t1, $zero, at_set
    lw      $t1, TIMER
    addi    $t1, $t1, WATCH_CYCLE
    addi    $t2, $t1, WATCH_ROOM
    bge     $t2, $t0, at_set
    move    $t0, $t1

at_set:
    sw      $t0, TIMER
    jr      $ra

brain_plan:
    jr      $ra

### bot memory (maps, plans, path search)
.data
.align 2
fs_work:                 .space 256
fs_mat:                  .space 64
fs_x:                    .space 8
fs_res0:                 .space 8
fs_piv:                  .space 8
base_tx:                 .word 0
base_ty:                 .word 0
obase_tx:                .word 0
obase_ty:                .word 0
rx0:                     .word 0
ry0:                     .word 0
rx1:                     .word 0
ry1:                     .word 0
cur_x:                   .word 0
cur_y:                   .word 0
cur_tx:                  .word 0
cur_ty:                  .word 0
synced:                  .word 1
drive_on:                .word 0
seg_arr:                 .word 0
seg_len:                 .word 0
seg_t0:                  .word 0
seg_sx:                  .word 0
seg_sy:                  .word 0
seg_vx:                  .word 0
seg_vy:                  .word 0
far_block:               .word 0
w_cnt:                   .word 0
danger_x:                .word -100, -100, -100, -100
danger_y:                .word -100, -100, -100, -100
danger_i:                .word 0
danger_n:                .word 0
w_dmin:                  .word 0
threat_d:                .word 0
hunt_boost:              .word 0
own_len:                 .word 0
edge_done:               .word 0
watch_now:               .word 0
swing_now:               .word 0
smudges:                 .word 0
opp_here:                .word 0
c_odist:                 .word 0
max_trail:               .word 0
plan_kind:               .word 0
plan_full:               .word 0
plan_x0:                 .word 0
plan_y0:                 .word 0
plan_x1:                 .word 0
plan_y1:                 .word 0
paint_now:               .word 0
best_score:              .word 0
best_full:               .word 0
best_n:                  .word 0
best_x0:                 .word 0
best_y0:                 .word 0
best_x1:                 .word 0
best_y1:                 .word 0
best_wx:                 .space 32
best_wy:                 .space 32
s_lo:                    .word 0
s_hi:                    .word 0
s_astep:                 .word 0
s_ostep:                 .word 0
s_line0:                 .word 0
s_maxk:                  .word 0
sfree:                   .space 120
wait_now:                .word 0
careful:                 .word 0
wall_bonks:              .word 0
halo_always:             .word 0
force_plain:             .word 0
opp_trail_n:             .word 0
c_area:                  .word 0
c_gain:                  .word 0
c_raid:                  .word 0
opp_land:                .word 0
c_oin:                   .word 0
opp_on:                  .word 0
opp_tx:                  .word 0
opp_ty:                  .word 0
c_first:                 .word 0
c_len:                   .word 0
c_ext:                   .word 0, 0, 0, 0
c_full:                  .word 0
c_rev:                   .word 0
c_plen:                  .word 0
c_den:                   .word 0
c_cost:                  .word 0
qx0:                     .word 0
qy0:                     .word 0
qx1:                     .word 0
qy1:                     .word 0
tx0:                     .word 0
ty0:                     .word 0
tx1:                     .word 0
ty1:                     .word 0
cw_n:                    .word 0
cw_x:                    .space 32
cw_y:                    .space 32
wp_n:                    .word 0
wp_i:                    .word 0
wp_x:                    .space 480
wp_y:                    .space 480
bfs_srcp:                .word 0
bfs_len:                 .word 0
bstamp:                  .word 0
pf_buf:                  .space 3600
ctab:                    .space 1024
pfx_tab:                 .space 3844
field:                   .space 900
blk:                     .space 900
pas:                     .space 900
.align 2
bfs_base:
pfield:                  .space 1024
ppas:                    .space 1024
bvis:                    .space 1024
bdist:                   .space 2048
bpar:                    .space 2048
bq:                      .space 2048


modetab:                 .space 1536
.align 2
kstack:                  .space 2048
kstack_top:              .word 0