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
    la      $a0, puzzle
    la      $a1, solution
    jal     fast_solve
    bne     $v0, $zero, submit_puzzle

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
# Edit after qualification 
LONG_TRAIL  = 40        # enemy trail this long is worth a long chase
LONG_REACH  = 30        # how far we go to cut a long enemy trail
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

    # Edit after qualification 

    # long enemy trail -> go cut it even mid loop
    bge     $v0, LONG_TRAIL, wt_long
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

# Edit after qualification 
wt_long:
    bgt     $v1, LONG_REACH, wt_ret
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

### field maps, rectangle, loop 

.text

brain_plan:
    sub     $sp, $sp, 4
    sw      $ra, 0($sp)
    la      $t0, field
    sw      $t0, SEARCH_FIELD
    lw      $t0, synced
    bne     $t0, $zero, bp_pos
    lw      $t0, BOT_X
    sw      $t0, cur_x
    lw      $t0, BOT_Y
    sw      $t0, cur_y

bp_pos:
    lw      $t0, cur_x
    div     $t0, $t0, 10
    sw      $t0, cur_tx
    lw      $t0, cur_y
    div     $t0, $t0, 10
    sw      $t0, cur_ty
    jal     build_maps
    lw      $t0, opp_trail_n
    bne     $t0, $zero, bp_back
    sw      $zero, far_block

bp_back:
    # touching the enemy -> step one tile away first
    jal     try_backoff
    bne     $v0, $zero, bp_ret

    lw      $t0, hunt_boost
    beq     $t0, $zero, bp_trail
    sw      $zero, hunt_boost
    li      $a0, WATCH_REACH
    addi    $a0, $a0, 4
    jal     try_hunt
    bne     $v0, $zero, bp_ret
    jal     try_far
    bne     $v0, $zero, bp_ret

bp_trail:
    # open trail -> get back onto our land
    lw      $t0, TRAIL_LENGTH
    beq     $t0, $zero, bp_hunt
    li      $a0, MODE_HOME
    li      $a1, 0
    jal     bfs
    bge     $v0, $zero, bp_esc_go

    li      $t0, 1
    sw      $t0, force_plain
    jal     build_maps
    sw      $zero, force_plain
    li      $a0, MODE_HOME
    li      $a1, 0
    jal     bfs
    bge     $v0, $zero, bp_esc_go

    # when there is way home ->  running into our own trail sends us home

    li      $a0, MODE_ESCAPE
    li      $a1, 0
    jal     bfs
    blt     $v0, $zero, bp_wait

bp_esc_go:
    move    $a0, $v0
    jal     path_from_bfs
    li      $t0, KIND_ESCAPE
    sw      $t0, plan_kind
    jal     steer_start
    beq     $v0, $zero, bp_wait
    j       bp_ret

bp_hunt:
    li      $t0, HUNT
    beq     $t0, $zero, bp_loop
    li      $a0, HUNT_DIST
    jal     try_hunt
    bne     $v0, $zero, bp_ret
    jal     try_far
    bne     $v0, $zero, bp_ret

bp_loop:
    jal     build_prefix
    jal     validate_r
    jal     pick_loop
    bne     $v0, $zero, bp_start

    lw      $t0, careful
    lw      $t1, danger_n
    or      $t0, $t0, $t1
    beq     $t0, $zero, bp_plain_try
    sw      $zero, careful
    sw      $zero, danger_n
    jal     pick_loop
    bne     $v0, $zero, bp_start

bp_plain_try:
    lw      $t0, synced
    beq     $t0, $zero, bp_pt
    lw      $t0, halo_always
    beq     $t0, $zero, bp_wait

bp_pt:
    li      $t0, 1
    sw      $t0, force_plain
    jal     build_maps
    sw      $zero, force_plain
    jal     build_prefix
    jal     pick_loop
    beq     $v0, $zero, bp_wait

bp_start:
    jal     start_loop
    bne     $v0, $zero, bp_ret

bp_wait:
    sw      $zero, plan_kind
    li      $t0, REGROW
    beq     $t0, $zero, bp_wait_t
    lw      $t0, max_trail
    addi    $t0, $t0, 2
    ble     $t0, MAX_TRAIL, bp_wait_m
    li      $t0, MAX_TRAIL

bp_wait_m:
    sw      $t0, max_trail

bp_wait_t:
    lw      $t1, wait_now
    lw      $t0, TIMER
    add     $t0, $t0, $t1
    sw      $t0, TIMER
    sll     $t1, $t1, 1
    ble     $t1, 160000, bp_wait_keep
    li      $t1, 160000

bp_wait_keep:
    sw      $t1, wait_now
    j       bp_out

bp_ret:
    li      $t0, WAIT_CYCLES
    sw      $t0, wait_now

bp_out:
    lw      $ra, 0($sp)
    add     $sp, $sp, 4
    jr      $ra

# build_maps: blocked maps, padded path maps and the prefix table
build_maps:
    # four tiles are checked at a time -> block walls and enemy base, count enemy trail
    la      $t0, field
    addi    $t9, $t0, 900
    li      $t8, 0x01010101
    li      $t3, 0

bm_blk:
    lw      $t4, 0($t0)
    srl     $t5, $t4, 4
    srl     $t6, $t4, 5
    srl     $t7, $t4, 1
    and     $t6, $t6, $t7
    nor     $t7, $t4, $zero
    and     $t6, $t6, $t7
    or      $t5, $t5, $t6
    and     $t5, $t5, $t8
    sw      $t5, 900($t0)
    srl     $t6, $t4, 3
    srl     $t7, $t4, 2
    nor     $t7, $t7, $zero
    and     $t6, $t6, $t7
    and     $t6, $t6, $t8
    beq     $t6, $zero, bm_blk_n
    mul     $t6, $t6, $t8
    srl     $t6, $t6, 24
    add     $t3, $t3, $t6

bm_blk_n:
    addi    $t0, $t0, 4
    bne     $t0, $t9, bm_blk
    sw      $t3, opp_trail_n

    li      $t0, BODY
    beq     $t0, $zero, bm_noopp
    lw      $t0, OTHER_X
    blt     $t0, $zero, bm_noopp

    lw      $t1, OTHER_Y
    div     $t0, $t0, 10
    div     $t1, $t1, 10
    mul     $t3, $t1, 30
    add     $t3, $t3, $t0
    la      $t2, blk
    add     $t3, $t3, $t2
    li      $t5, 1
    sb      $t5, 0($t3)
    beq     $t0, 0, bm_o1

    sb      $t5, -1($t3)

bm_o1:
    beq     $t0, 29, bm_o2
    sb      $t5, 1($t3)

bm_o2:
    beq     $t1, 0, bm_o3
    sb      $t5, -30($t3)

bm_o3:
    beq     $t1, 29, bm_noopp
    sb      $t5, 30($t3)

bm_noopp:
    lw      $t0, force_plain
    bne     $t0, $zero, bm_plain
    lw      $t0, synced
    beq     $t0, $zero, bm_halo
    lw      $t0, halo_always
    bne     $t0, $zero, bm_halo

bm_plain:
    # path map = blocked map, two tiles at a time
    la      $t0, field
    la      $t1, pfield
    addi    $t1, $t1, 32
    li      $t2, 0

bm_pr:
    addi    $t3, $t0, 30

bm_px:
    lhu     $t4, 0($t0)
    sh      $t4, 0($t1)
    lhu     $t5, 900($t0)
    sh      $t5, 1800($t0)
    sh      $t5, 1024($t1)
    addi    $t0, $t0, 2
    addi    $t1, $t1, 2
    bne     $t0, $t3, bm_px
    addi    $t1, $t1, 2
    addi    $t2, $t2, 1
    blt     $t2, 30, bm_pr
    jr      $ra

bm_halo:
    la      $t0, field
    la      $t1, pfield
    addi    $t1, $t1, 32
    li      $t2, 0
    li      $t9, 0x0101

bm_hr:
    addi    $t3, $t0, 30
    beq     $t2, 0, bm_hedge
    beq     $t2, 29, bm_hedge
    li      $t8, 1

bm_hx:
    lhu     $t4, 900($t0)
    lhu     $t5, 870($t0)
    or      $t6, $t4, $t5
    lhu     $t5, 930($t0)
    or      $t6, $t6, $t5
    sll     $t5, $t4, 8
    or      $t6, $t6, $t5
    srl     $t5, $t4, 8
    or      $t6, $t6, $t5
    lbu     $t5, 899($t0)
    or      $t6, $t6, $t5
    lbu     $t5, 902($t0)
    sll     $t5, $t5, 8
    or      $t6, $t6, $t5
    or      $t6, $t6, $t8
    andi    $t6, $t6, 0xffff
    sh      $t6, 1800($t0)
    sh      $t6, 1024($t1)
    lhu     $t4, 0($t0)
    sh      $t4, 0($t1)
    addi    $t0, $t0, 2
    addi    $t1, $t1, 2

    li      $t8, 0
    addi    $t5, $t0, 2
    bne     $t5, $t3, bm_hx_n
    li      $t8, 0x0100

bm_hx_n:
    bne     $t0, $t3, bm_hx
    j       bm_hnext

bm_hedge:
    lhu     $t4, 0($t0)
    sh      $t4, 0($t1)
    sh      $t9, 1800($t0)
    sh      $t9, 1024($t1)
    addi    $t0, $t0, 2
    addi    $t1, $t1, 2
    bne     $t0, $t3, bm_hedge

bm_hnext:
    addi    $t1, $t1, 2
    addi    $t2, $t2, 1
    blt     $t2, 30, bm_hr
    jr      $ra

# build_prefix: the prefix table -> plan the loop

build_prefix:
    # row 0 is zero
    la      $t0, pfx_tab
    li      $t1, 0

bm_z:
    sw      $zero, 0($t0)
    addi    $t0, $t0, 4
    addi    $t1, $t1, 1
    blt     $t1, 31, bm_z
    la      $t2, pfx_tab
    la      $t7, field
    la      $t6, ctab
    li      $t1, 0

bm_y:
    sw      $zero, 0($t0)
    li      $t4, 0
    addi    $t9, $t7, 30

bm_x:
    lbu     $t5, 0($t7)
    sll     $t5, $t5, 2
    add     $t5, $t5, $t6
    lw      $t5, 0($t5)
    lbu     $t8, 1800($t7)
    sll     $t8, $t8, 20
    add     $t4, $t4, $t5
    add     $t4, $t4, $t8
    lw      $t5, 4($t2)
    add     $t5, $t5, $t4
    sw      $t5, 4($t0)
    addi    $t2, $t2, 4
    addi    $t0, $t0, 4
    addi    $t7, $t7, 1
    bne     $t7, $t9, bm_x

    # next table row

    addi    $t2, $t2, 4
    addi    $t0, $t0, 4
    addi    $t1, $t1, 1
    blt     $t1, 30, bm_y
    jr      $ra

# rsum($a0 x0, $a1 y0, $a2 x1, $a3 y1, $t9 table): packed counts in the rectangle
rsum:
    ble     $a0, $a2, rs_x
    move    $t0, $a0
    move    $a0, $a2
    move    $a2, $t0

rs_x:
    ble     $a1, $a3, rs_y
    move    $t0, $a1
    move    $a1, $a3
    move    $a3, $t0

rs_y:
    # table rows are 31 words = 124 bytes
    addi    $t0, $a3, 1
    mul     $t0, $t0, 124
    add     $t0, $t0, $t9
    mul     $t1, $a1, 124
    add     $t1, $t1, $t9
    addi    $t2, $a2, 1

    sll     $t2, $t2, 2
    sll     $t3, $a0, 2
    add     $t4, $t0, $t2
    lw      $v0, 0($t4)

    add     $t4, $t1, $t2
    lw      $t4, 0($t4)

    sub     $v0, $v0, $t4
    add     $t4, $t0, $t3
    lw      $t4, 0($t4)

    sub     $v0, $v0, $t4
    add     $t4, $t1, $t3
    lw      $t4, 0($t4)

    add     $v0, $v0, $t4
    jr      $ra

# hits_obase($a0 x0, $a1 y0, $a2 x1, $a3 y1) -> $v0 = 1 if it touches the enemy base

hits_obase:
    li      $v0, 0
    lw      $t0, obase_tx
    lw      $t1, obase_ty
    addi    $t2, $t0, 1
    bgt     $a0, $t2, hb_ret
    sub     $t2, $t0, 1
    blt     $a2, $t2, hb_ret

    addi    $t2, $t1, 1
    bgt     $a1, $t2, hb_ret
    sub     $t2, $t1, 1
    blt     $a3, $t2, hb_ret

    li      $v0, 1

hb_ret:
    jr      $ra

# pick_loop: tries strips, corners and U shapes; $v0 = 1 if one is good
pick_loop:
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
    sw      $zero, best_score
    lw      $t0, NUM_PAINT
    sw      $t0, paint_now

    li      $a0, 0
    li      $a1, 0
    li      $a2, 29
    li      $a3, 29
    la      $t9, pfx_tab

    jal     rsum
    srl     $v0, $v0, 10
    andi    $v0, $v0, 0x3ff
    sw      $v0, opp_land

    li      $t1, 1
    lw      $t0, rx0
    beq     $t0, $zero, pl_edge
    lw      $t0, ry0
    beq     $t0, $zero, pl_edge
    lw      $t0, rx1
    beq     $t0, 29, pl_edge
    lw      $t0, ry1
    beq     $t0, 29, pl_edge
    li      $t1, 0

pl_edge:
    sw      $t1, edge_done

    sw      $zero, opp_on
    sw      $zero, opp_here
    lw      $t0, OTHER_X
    blt     $t0, $zero, pl_alone

    lw      $t1, OTHER_Y
    div     $t0, $t0, 10
    div     $t1, $t1, 10
    sw      $t0, opp_tx
    sw      $t1, opp_ty
    lw      $t2, careful
    sgt     $t2, $t2, $zero
    sw      $t2, opp_on
    li      $t2, 1
    sw      $t2, opp_here

pl_alone:
    li      $s0, 0

pl_side:
    bge     $s0, 4, pl_done
    sw      $s0, c_first
    li      $t0, 1
    sw      $t0, c_len

    move    $a0, $s0
    jal     side_setup
    li      $s2, 1

pl_u:
    lw      $t0, s_maxk
    bgt     $s2, $t0, pl_pair
    lw      $s3, s_lo
    li      $s4, -1
    li      $s5, -1

    # far tile of the first column

    lw      $t1, s_astep
    mul     $s6, $t1, $s3
    lw      $t2, s_line0
    add     $s6, $s6, $t2
    sub     $t2, $s2, 1
    lw      $t3, s_ostep

    mul     $t2, $t2, $t3
    add     $s6, $s6, $t2
    la      $t0, pas
    add     $s6, $s6, $t0
    la      $s7, sfree

pl_scan:
    lw      $t0, s_hi
    bgt     $s3, $t0, pl_scan_end
    lbu     $t2, 0($s6)
    beq     $t2, $zero, pl_open

    # run ends at a wall

    jal     try_span
    li      $s4, -1
    li      $s5, -1
    j       pl_scan_next

pl_open:
    lw      $t1, 0($s7)
    blt     $t1, $s2, pl_scan_next
    bge     $s4, $zero, pl_have_a
    move    $s4, $s3

pl_have_a:
    move    $s5, $s3

pl_scan_next:
    addi    $s3, $s3, 1
    lw      $t1, s_astep
    add     $s6, $s6, $t1
    addi    $s7, $s7, 4
    j       pl_scan

pl_scan_end:
    jal     try_span
    addi    $s2, $s2, 1
    j       pl_u

pl_pair:
    jal     q_full
    li      $t0, 2
    sw      $t0, c_len
    li      $s2, 1

pl_pair_a:
    bgt     $s2, PAIR_MAX, pl_three
    li      $s3, 1

pl_pair_b:
    bgt     $s3, PAIR_MAX, pl_pair_a_next
    jal     clear_ext
    sll     $t0, $s0, 2
    sw      $s2, c_ext($t0)
    addi    $t0, $t0, 4
    andi    $t0, $t0, 12
    sw      $s3, c_ext($t0)
    jal     eval_cand

    bne     $v0, $zero, pl_pair_a_next
    addi    $s3, $s3, PAIR_STEP
    j       pl_pair_b

pl_pair_a_next:
    addi    $s2, $s2, PAIR_STEP
    j       pl_pair_a

pl_three:
    li      $t0, 3
    sw      $t0, c_len
    li      $s2, 1

pl_three_d:
    bgt     $s2, PAIR_MAX, pl_side_next
    jal     clear_ext
    sll     $t0, $s0, 2
    sw      $s2, c_ext($t0)
    addi    $t0, $t0, 4
    andi    $t0, $t0, 12
    sw      $s2, c_ext($t0)
    addi    $t0, $t0, 4
    andi    $t0, $t0, 12
    sw      $s2, c_ext($t0)
    jal     eval_cand

    bne     $v0, $zero, pl_side_next
    addi    $s2, $s2, PAIR_STEP
    j       pl_three_d

pl_side_next:
    addi    $s0, $s0, 1
    j       pl_side

pl_done:
    lw      $v0, best_score
    sgt     $v0, $v0, $zero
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

try_span:
    blt     $s4, $zero, ts_ret
    ble     $s5, $s4, ts_ret
    sub     $sp, $sp, 4
    sw      $ra, 0($sp)
    jal     q_full
    lw      $t0, s_lo
    lw      $t1, s_hi
    seq     $t2, $t0, $s4
    seq     $t3, $t1, $s5
    and     $t2, $t2, $t3
    sw      $t2, c_full
    andi    $t0, $s0, 1
    bne     $t0, $zero, ts_vert

    sw      $s4, qx0
    sw      $s5, qx1
    j       ts_eval

ts_vert:
    sw      $s4, qy0
    sw      $s5, qy1

ts_eval:
    li      $t0, 1
    sw      $t0, c_len
    jal     clear_ext
    sll     $t0, $s0, 2
    sw      $s2, c_ext($t0)
    jal     eval_cand

    lw      $ra, 0($sp)
    add     $sp, $sp, 4

ts_ret:
    jr      $ra

# q_full (q rect = our rectangle)
q_full:
    lw      $t0, rx0
    sw      $t0, qx0
    lw      $t0, ry0
    sw      $t0, qy0
    lw      $t0, rx1
    sw      $t0, qx1
    lw      $t0, ry1
    sw      $t0, qy1
    li      $t0, 1
    sw      $t0, c_full
    jr      $ra

clear_ext:
    sw      $zero, c_ext
    sw      $zero, c_ext+4
    sw      $zero, c_ext+8
    sw      $zero, c_ext+12
    jr      $ra

# side_setup($a0 side 0 top 1 right 2 bottom 3 left)
side_setup:
    lw      $t0, rx0
    lw      $t1, ry0
    lw      $t2, rx1
    lw      $t3, ry1
    beq     $a0, 0, ssu_top
    beq     $a0, 1, ssu_right
    beq     $a0, 2, ssu_bottom

    # left

    sw      $t1, s_lo
    sw      $t3, s_hi
    li      $t4, 30
    sw      $t4, s_astep
    li      $t4, -1
    sw      $t4, s_ostep
    sub     $t4, $t0, 1
    sw      $t4, s_line0
    move    $t5, $t0
    j       ssu_max

ssu_top:
    sw      $t0, s_lo
    sw      $t2, s_hi
    li      $t4, 1
    sw      $t4, s_astep
    li      $t4, -30
    sw      $t4, s_ostep
    sub     $t4, $t1, 1
    mul     $t4, $t4, 30
    sw      $t4, s_line0
    move    $t5, $t1
    j       ssu_max

ssu_right:
    sw      $t1, s_lo
    sw      $t3, s_hi
    li      $t4, 30
    sw      $t4, s_astep
    li      $t4, 1
    sw      $t4, s_ostep
    addi    $t4, $t2, 1
    sw      $t4, s_line0
    li      $t5, 29
    sub     $t5, $t5, $t2
    j       ssu_max

ssu_bottom:
    sw      $t0, s_lo
    sw      $t2, s_hi
    li      $t4, 1
    sw      $t4, s_astep
    li      $t4, 30
    sw      $t4, s_ostep
    addi    $t4, $t3, 1
    mul     $t4, $t4, 30
    sw      $t4, s_line0
    li      $t5, 29
    sub     $t5, $t5, $t3

ssu_max:
    ble     $t5, DEPTH_MAX, ssu_keep
    li      $t5, DEPTH_MAX

ssu_keep:
    sw      $t5, s_maxk

    # clear depth for every column of the side

    lw      $t0, s_lo
    lw      $t6, s_astep
    lw      $t7, s_ostep

ssu_col:
    lw      $t1, s_hi
    bgt     $t0, $t1, ssu_done
    mul     $t2, $t0, $t6
    lw      $t3, s_line0
    add     $t2, $t2, $t3
    li      $t3, 0

ssu_k:
    bge     $t3, $t5, ssu_store
    la      $t4, pas
    add     $t4, $t4, $t2
    lbu     $t4, 0($t4)
    bne     $t4, $zero, ssu_store
    addi    $t3, $t3, 1
    add     $t2, $t2, $t7
    j       ssu_k

ssu_store:
    lw      $t1, s_lo
    sub     $t1, $t0, $t1
    sll     $t1, $t1, 2
    sw      $t3, sfree($t1)
    addi    $t0, $t0, 1
    j       ssu_col

ssu_done:
    jr      $ra


# $v0 = 0 keep going deeper, 1 stop going deeper
eval_cand:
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

    lw      $s0, qx0
    lw      $t0, c_ext+12
    sub     $s0, $s0, $t0
    lw      $s1, qy0
    lw      $t0, c_ext
    sub     $s1, $s1, $t0
    lw      $s2, qx1
    lw      $t0, c_ext+4
    add     $s2, $s2, $t0
    lw      $s3, qy1
    lw      $t0, c_ext+8
    add     $s3, $s3, $t0

    li      $v0, 1
    blt     $s0, 0, ec_ret
    blt     $s1, 0, ec_ret
    bgt     $s2, 29, ec_ret
    bgt     $s3, 29, ec_ret

    # stay away from where we were smudged (pls come in clutch)

    lw      $t0, danger_n
    blez    $t0, ec_safe_spot
    li      $t3, 0

ec_spot:
    lw      $t0, danger_x($t3)
    lw      $t1, danger_y($t3)
    addi    $t3, $t3, 4
    addi    $t2, $s0, -DANGER_PAD
    blt     $t0, $t2, ec_spot_n
    addi    $t2, $s2, DANGER_PAD
    bgt     $t0, $t2, ec_spot_n
    addi    $t2, $s1, -DANGER_PAD
    blt     $t1, $t2, ec_spot_n
    addi    $t2, $s3, DANGER_PAD
    bgt     $t1, $t2, ec_spot_n
    j       ec_ret

ec_spot_n:
    blt     $t3, 16, ec_spot

ec_safe_spot:
    # a loop around the enemy base is allowed, the path check keeps us off it -> MUST HAVE!
    li      $t0, BASE_RAID
    bne     $t0, $zero, ec_raid_ok
    move    $a0, $s0
    move    $a1, $s1
    move    $a2, $s2
    move    $a3, $s3
    jal     hits_obase
    bne     $v0, $zero, ec_ret

ec_raid_ok:
    sw      $s0, tx0
    sw      $s1, ty0
    sw      $s2, tx1
    sw      $s3, ty1
    
    lw      $s4, c_first
    lw      $s5, c_len
    add     $t0, $s4, $s5
    sub     $t0, $t0, 1
    andi    $t0, $t0, 3
    sll     $t1, $s4, 2
    lw      $s7, c_ext($t1)
    sll     $t1, $t0, 2
    lw      $t1, c_ext($t1)
    add     $s7, $s7, $t1

    # outer sides: width w, height h

    sub     $t2, $s2, $s0
    sub     $t3, $s3, $s1
    andi    $t4, $s4, 1
    beq     $s5, 1, ec_one
    add     $s7, $s7, $t2
    add     $s7, $s7, $t3
    beq     $s5, 2, ec_side_done
    
ec_one:
    beq     $t4, $zero, ec_one_w
    add     $s7, $s7, $t3
    j       ec_side_done

ec_one_w:
    add     $s7, $s7, $t2

ec_side_done:
    sw      $s7, c_plen
    
    sw      $zero, c_raid
    lw      $t0, obase_tx
    lw      $t1, obase_ty
    addi    $t2, $t0, -1
    ble     $t2, $s0, ec_len
    addi    $t2, $t0, 1
    bge     $t2, $s2, ec_len

    addi    $t2, $t1, -1
    ble     $t2, $s1, ec_len
    addi    $t2, $t1, 1
    bge     $t2, $s3, ec_len
    li      $t2, 1
    sw      $t2, c_raid

ec_len:
    li      $v0, 1
    lw      $t0, max_trail
    lw      $t2, c_raid
    beq     $t2, $zero, ec_len_chk
    addi    $t0, $t0, RAID_EXTRA

ec_len_chk:
    lw      $t2, paint_now
    addi    $t2, $t2, PAINT_SLACK
    ble     $t0, $t2, ec_len_p
    move    $t0, $t2

ec_len_p:
    bgt     $s7, $t0, ec_ret

    # this detects how close the enemy is to the loop

    sw      $zero, c_odist
    lw      $t0, opp_here
    beq     $t0, $zero, ec_safe
    lw      $t0, opp_tx
    lw      $t1, opp_ty
    li      $t2, 0
    sub     $t3, $s0, $t0
    bgtz    $t3, ec_dx
    sub     $t3, $t0, $s2
    blez    $t3, ec_ddy

ec_dx:
    move    $t2, $t3

ec_ddy:
    sub     $t3, $s1, $t1
    bgtz    $t3, ec_dy
    sub     $t3, $t1, $s3
    blez    $t3, ec_dsum

ec_dy:
    add     $t2, $t2, $t3

ec_dsum:
    sw      $t2, c_odist
    lw      $t0, opp_on
    beq     $t0, $zero, ec_safe

    # careful-> finish before the enemy can reach the loop

    addi    $t3, $s7, SAFE_GAP
    bgt     $t3, $t2, ec_ret

ec_safe:
    move    $a0, $s0
    move    $a1, $s1
    move    $a2, $s2
    move    $a3, $s3
    la      $t9, pfx_tab
    jal     rsum

    srl     $t1, $v0, 10
    andi    $t1, $t1, 0x3ff
    sw      $t1, c_oin
    lw      $t2, swing_now
    mul     $t1, $t1, $t2
    andi    $v0, $v0, 0x3ff
    li      $t2, SWING_SAFE
    beq     $t2, $zero, ec_swing

    lw      $t2, opp_here
    beq     $t2, $zero, ec_swing

    lw      $t2, c_odist
    lw      $t3, c_plen
    bgt     $t2, $t3, ec_swing
    li      $t1, 0

ec_swing:
    add     $v0, $v0, $t1
    lw      $t2, c_raid
    beq     $t2, $zero, ec_no_raid
    li      $t2, RAID_LOSS
    beq     $t2, $zero, ec_no_raid

    lw      $t2, opp_land
    lw      $t3, c_oin
    sub     $t2, $t2, $t3
    blez    $t2, ec_no_raid
    add     $v0, $v0, $t2

ec_no_raid:
    # land touching the map edge cannot be boxed in
    lw      $t3, edge_done
    bne     $t3, $zero, ec_gain_set
    beq     $s0, $zero, ec_edge
    beq     $s1, $zero, ec_edge
    beq     $s2, 29, ec_edge
    bne     $s3, 29, ec_gain_set

ec_edge:
    addi    $v0, $v0, EDGE_BONUS

ec_gain_set:
    sw      $v0, c_gain
    move    $t1, $v0
    sll     $t1, $t1, 10
    addi    $t0, $s7, OVERHEAD
    mul     $t2, $s7, $s7
    div     $t2, $t2, RISK_DIV

    add     $t0, $t0, $t2
    div     $t1, $t1, $t0
    li      $v0, 0
    lw      $t2, best_score
    ble     $t1, $t2, ec_ret

    # walk to the nearer end

    move    $a0, $s4
    li      $a1, 0
    jal     corner
    lw      $t0, cur_tx
    lw      $t1, cur_ty
    sub     $t2, $v0, $t0
    abs     $t2, $t2
    sub     $t3, $v1, $t1
    abs     $t3, $t3
    add     $s6, $t2, $t3
    add     $a0, $s4, $s5
    andi    $a0, $a0, 3
    li      $a1, 0
    jal     corner

    lw      $t0, cur_tx
    lw      $t1, cur_ty
    sub     $t2, $v0, $t0
    abs     $t2, $t2
    sub     $t3, $v1, $t1
    abs     $t3, $t3
    add     $t5, $t2, $t3
    li      $t6, 0
    ble     $s6, $t5, ec_near
    move    $s6, $t5
    li      $t6, 1

ec_near:
    sw      $t6, c_rev
    # time cost
    add     $t0, $s7, $s6
    addi    $t0, $t0, OVERHEAD
    mul     $t1, $s7, $s7
    div     $t1, $t1, RISK_DIV

    add     $t0, $t0, $t1
    lw      $t1, opp_here
    beq     $t1, $zero, ec_den

    lw      $t1, c_odist
    sub     $t1, $s7, $t1
    blez    $t1, ec_den
    mul     $t1, $t1, SOFT_RISK
    add     $t0, $t0, $t1

ec_den:
    sw      $t0, c_den

    # gain with walking

    lw      $t1, c_gain
    sll     $t1, $t1, 10
    div     $t1, $t1, $t0
    li      $v0, 0
    lw      $t2, best_score
    ble     $t1, $t2, ec_ret

    # corner list: q corner, t corners, q corner

    li      $s6, 0
    move    $a0, $s4
    li      $a1, 0
    jal     corner
    jal     cw_push
    li      $s7, 0

ec_tc:
    bgt     $s7, $s5, ec_qc
    add     $a0, $s4, $s7
    andi    $a0, $a0, 3
    li      $a1, 1
    jal     corner
    jal     cw_push
    addi    $s7, $s7, 1
    j       ec_tc

ec_qc:
    add     $a0, $s4, $s5
    andi    $a0, $a0, 3
    li      $a1, 0
    jal     corner
    jal     cw_push
    sw      $s6, cw_n

    # the first tile must be open too

    lw      $a0, cw_x
    lw      $a1, cw_y
    move    $a2, $a0
    move    $a3, $a1
    la      $t9, pfx_tab
    jal     rsum
    srl     $t0, $v0, 20
    bne     $t0, $zero, ec_none

    li      $s7, 1
    sw      $zero, c_cost

ec_leg:
    bge     $s7, $s6, ec_gain
    sll     $t0, $s7, 2
    addi    $t5, $t0, -4
    lw      $a0, cw_x($t5)
    lw      $a1, cw_y($t5)
    lw      $a2, cw_x($t0)
    lw      $a3, cw_y($t0)

    # step one tile toward the end

    slt     $t1, $a0, $a2
    slt     $t2, $a2, $a0
    sub     $t1, $t1, $t2
    add     $a0, $a0, $t1
    slt     $t1, $a1, $a3
    slt     $t2, $a3, $a1
    sub     $t1, $t1, $t2
    add     $a1, $a1, $t1
    la      $t9, pfx_tab
    jal     rsum

    srl     $t0, $v0, 20
    bne     $t0, $zero, ec_none
    andi    $v0, $v0, 0x3ff
    lw      $t0, c_cost
    add     $t0, $t0, $v0
    sw      $t0, c_cost
    addi    $s7, $s7, 1
    j       ec_leg

ec_gain:
    lw      $t0, c_cost
    addi    $t0, $t0, PAINT_SPARE
    lw      $t1, paint_now
    bgt     $t0, $t1, ec_none
    lw      $v0, c_gain
    sll     $t1, $v0, 10
    lw      $t0, c_den
    div     $t1, $t1, $t0
    lw      $t2, best_score
    ble     $t1, $t2, ec_none
  
    sw      $t1, best_score
    sw      $s0, best_x0
    sw      $s1, best_y0
    sw      $s2, best_x1
    sw      $s3, best_y1
    lw      $t0, c_full
    sw      $t0, best_full
    sw      $s6, best_n
    lw      $t5, c_rev
    li      $t0, 0

ec_copy:
    bge     $t0, $s6, ec_none
    move    $t1, $t0
    beq     $t5, $zero, ec_copy_fwd
    sub     $t1, $s6, 1
    sub     $t1, $t1, $t0

ec_copy_fwd:
    sll     $t1, $t1, 2
    lw      $t2, cw_x($t1)
    lw      $t3, cw_y($t1)
    sll     $t4, $t0, 2
    sw      $t2, best_wx($t4)
    sw      $t3, best_wy($t4)
    addi    $t0, $t0, 1
    j       ec_copy

ec_none:
    li      $v0, 0

ec_ret:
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

# corner($a0 index 0 tl 1 tr 2 br 3 bl, $a1 0 = q rect 1 = t rect): $v0 x, $v1 y
corner:
    lw      $t0, qx0
    lw      $t1, qy0
    lw      $t2, qx1
    lw      $t3, qy1

    beq     $a1, $zero, cn_pick

    lw      $t0, tx0
    lw      $t1, ty0
    lw      $t2, tx1
    lw      $t3, ty1

cn_pick:
    move    $v0, $t0
    move    $v1, $t1
    beq     $a0, 0, cn_ret
    move    $v0, $t2
    beq     $a0, 1, cn_ret
    move    $v1, $t3
    beq     $a0, 2, cn_ret
    move    $v0, $t0

cn_ret:
    jr      $ra

# cw_push: adds ($v0, $v1) as corner $s6
cw_push:
    sll     $t0, $s6, 2
    sw      $v0, cw_x($t0)
    sw      $v1, cw_y($t0)
    addi    $s6, $s6, 1
    jr      $ra

# start_loop: drive to the chosen loop and around it
start_loop:
    sub     $sp, $sp, 8
    sw      $ra, 0($sp)
    sw      $s0, 4($sp)
    lw      $t0, best_wy
    mul     $a1, $t0, 30
    lw      $t0, best_wx
    add     $a1, $a1, $t0
    move    $s0, $a1
    li      $a0, MODE_TRANSIT
    jal     bfs

    bge     $v0, $zero, sl_path

    # no path on our land, allow any tile (helps gain a bunch of extra points) 

    li      $a0, MODE_ANY
    move    $a1, $s0
    jal     bfs
    blt     $v0, $zero, sl_fail

sl_path:
    move    $a0, $v0
    jal     path_from_bfs
    li      $s0, 1

sl_add:
    lw      $t0, best_n
    bge     $s0, $t0, sl_go
    sll     $t0, $s0, 2
    lw      $a0, best_wx($t0)
    lw      $a1, best_wy($t0)
    jal     wp_add
    addi    $s0, $s0, 1
    j       sl_add

sl_go:
    lw      $t0, best_x0
    sw      $t0, plan_x0
    lw      $t0, best_y0
    sw      $t0, plan_y0
    lw      $t0, best_x1
    sw      $t0, plan_x1
    lw      $t0, best_y1
    sw      $t0, plan_y1
    lw      $t0, best_full
    sw      $t0, plan_full
    li      $t0, KIND_LOOP
    sw      $t0, plan_kind
    jal     steer_start

    j       sl_ret

sl_fail:
    lw      $t2, danger_i
    addi    $t3, $t2, 4
    andi    $t3, $t3, 12
    sw      $t3, danger_i
    lw      $t0, best_wx
    sw      $t0, danger_x($t2)
    lw      $t0, best_wy
    sw      $t0, danger_y($t2)
    li      $t0, 2
    sw      $t0, danger_n
    li      $v0, 0
    
sl_ret:
    lw      $ra, 0($sp)
    lw      $s0, 4($sp)
    add     $sp, $sp, 8
    jr      $ra

### rectangle check -> keeps our rectangle on land we own
.text
# validate_r -> fit the rectangle to our land (owned or wall border)
validate_r:
    sub     $sp, $sp, 4
    sw      $ra, 0($sp)

    # land inside it got taken -> start again from the base
    la      $t9, pfx_tab
    lw      $a0, rx0
    lw      $a1, ry0
    lw      $a2, rx1
    lw      $a3, ry1
    jal     rsum
    andi    $v0, $v0, 0x3ff
    beq     $v0, $zero, vr_loop
    lw      $t0, base_tx
    sub     $t1, $t0, 1
    sw      $t1, rx0
    addi    $t1, $t0, 1
    sw      $t1, rx1
    lw      $t0, base_ty
    sub     $t1, $t0, 1
    sw      $t1, ry0
    addi    $t1, $t0, 1
    sw      $t1, ry1

vr_loop:
    la      $t9, pfx_tab

    # top row
    lw      $a0, rx0
    lw      $a1, ry0
    lw      $a2, rx1
    move    $a3, $a1
    jal     rsum
    andi    $v0, $v0, 0x3ff
    beq     $v0, $zero, vr_bottom
    lw      $t0, ry0
    lw      $t1, base_ty
    sub     $t1, $t1, 1
    bge     $t0, $t1, vr_bottom
    addi    $t0, $t0, 1
    sw      $t0, ry0
    j       vr_loop

vr_bottom:
    lw      $a0, rx0
    lw      $a1, ry1
    lw      $a2, rx1
    move    $a3, $a1
    jal     rsum
    andi    $v0, $v0, 0x3ff
    beq     $v0, $zero, vr_left
    lw      $t0, ry1
    lw      $t1, base_ty
    addi    $t1, $t1, 1
    ble     $t0, $t1, vr_left
    sub     $t0, $t0, 1
    sw      $t0, ry1
    j       vr_loop

vr_left:
    lw      $a0, rx0
    lw      $a1, ry0
    move    $a2, $a0
    lw      $a3, ry1
    jal     rsum
    andi    $v0, $v0, 0x3ff
    beq     $v0, $zero, vr_right
    lw      $t0, rx0
    lw      $t1, base_tx
    sub     $t1, $t1, 1
    bge     $t0, $t1, vr_right
    addi    $t0, $t0, 1
    sw      $t0, rx0
    j       vr_loop

vr_right:
    lw      $a0, rx1
    lw      $a1, ry0
    move    $a2, $a0
    lw      $a3, ry1
    jal     rsum
    andi    $v0, $v0, 0x3ff
    beq     $v0, $zero, vr_grow_top
    lw      $t0, rx1
    lw      $t1, base_tx
    addi    $t1, $t1, 1
    ble     $t0, $t1, vr_grow_top
    sub     $t0, $t0, 1
    sw      $t0, rx1
    j       vr_loop

    # grow over lines that are already ours
vr_grow_top:
    lw      $a1, ry0
    beq     $a1, $zero, vr_grow_bottom
    sub     $a1, $a1, 1
    lw      $a0, rx0
    lw      $a2, rx1
    move    $a3, $a1
    jal     line_free
    beq     $v0, $zero, vr_grow_bottom
    lw      $t0, ry0
    sub     $t0, $t0, 1
    sw      $t0, ry0
    j       vr_loop

vr_grow_bottom:
    lw      $a1, ry1
    beq     $a1, 29, vr_grow_left
    addi    $a1, $a1, 1
    lw      $a0, rx0
    lw      $a2, rx1
    move    $a3, $a1
    jal     line_free
    beq     $v0, $zero, vr_grow_left
    lw      $t0, ry1
    addi    $t0, $t0, 1
    sw      $t0, ry1
    j       vr_loop

vr_grow_left:
    lw      $a0, rx0
    beq     $a0, $zero, vr_grow_right
    sub     $a0, $a0, 1
    lw      $a1, ry0
    move    $a2, $a0
    lw      $a3, ry1
    jal     line_free
    beq     $v0, $zero, vr_grow_right
    lw      $t0, rx0
    sub     $t0, $t0, 1
    sw      $t0, rx0
    j       vr_loop

vr_grow_right:
    lw      $a0, rx1
    beq     $a0, 29, vr_done
    addi    $a0, $a0, 1
    lw      $a1, ry0
    move    $a2, $a0
    lw      $a3, ry1
    jal     line_free
    beq     $v0, $zero, vr_done
    lw      $t0, rx1
    addi    $t0, $t0, 1
    sw      $t0, rx1
    j       vr_loop

vr_done:
    lw      $ra, 0($sp)
    add     $sp, $sp, 4
    jr      $ra

# line_free($a0 x0, $a1 y0, $a2 x1, $a3 y1) -> $v0 = 1 if all ours or wall, off the enemy base
line_free:
    sub     $sp, $sp, 20
    sw      $ra, 0($sp)
    sw      $a0, 4($sp)
    sw      $a1, 8($sp)
    sw      $a2, 12($sp)
    sw      $a3, 16($sp)
    jal     hits_obase
    li      $t5, 0
    bne     $v0, $zero, lf_ret
    lw      $a0, 4($sp)
    lw      $a1, 8($sp)
    lw      $a2, 12($sp)
    lw      $a3, 16($sp)
    la      $t9, pfx_tab
    jal     rsum
    andi    $v0, $v0, 0x3ff
    seq     $t5, $v0, $zero

lf_ret:
    move    $v0, $t5
    lw      $ra, 0($sp)
    add     $sp, $sp, 20
    jr      $ra

### moves that are not loops -> back off, hunt, escape, path search
.text
# try_backoff -> if we touch the enemy, move one tile straight away ($v0 = 1 if moving)
try_backoff:
    sub     $sp, $sp, 4
    sw      $ra, 0($sp)
    li      $v0, 0
    lw      $t0, OTHER_X
    blt     $t0, $zero, tb_ret
    lw      $t1, OTHER_Y
    lw      $t2, BOT_X
    lw      $t3, BOT_Y
    sub     $t4, $t2, $t0
    sub     $t5, $t3, $t1
    abs     $t6, $t4
    abs     $t7, $t5
    add     $t8, $t6, $t7
    bge     $t8, 16, tb_ret
    lw      $a0, cur_tx
    lw      $a1, cur_ty
    blt     $t6, $t7, tb_y
    li      $t9, 1
    bge     $t4, $zero, tb_xs
    li      $t9, -1

tb_xs:
    add     $a0, $a0, $t9
    j       tb_check

tb_y:
    li      $t9, 1
    bge     $t5, $zero, tb_ys
    li      $t9, -1

tb_ys:
    add     $a1, $a1, $t9

tb_check:
    blt     $a0, 0, tb_ret
    bgt     $a0, 29, tb_ret
    blt     $a1, 0, tb_ret
    bgt     $a1, 29, tb_ret
    mul     $t0, $a1, 30
    add     $t0, $t0, $a0
    la      $t1, blk
    add     $t1, $t1, $t0
    lbu     $t1, 0($t1)
    bne     $t1, $zero, tb_ret
    sw      $zero, wp_n
    jal     wp_add
    sw      $zero, plan_kind
    jal     steer_start

tb_ret:
    lw      $ra, 0($sp)
    add     $sp, $sp, 4
    jr      $ra

# try_hunt($a0 reach) -> $v0 = 1 if we left to smudge an enemy trail
try_hunt:
    sub     $sp, $sp, 4
    sw      $ra, 0($sp)
    move    $a1, $a0
    lw      $t2, opp_trail_n
    li      $v0, 0
    blt     $t2, HUNT_MIN, th_ret
    # Edit after qualification 
    # long enemy trail -> chase it from further away
    blt     $t2, LONG_TRAIL, th_go
    li      $a1, LONG_REACH

th_go:
    li      $a0, MODE_HUNT
    jal     bfs
    blt     $v0, $zero, th_no

    # only go if we have the paint to get there
    lw      $t1, bfs_len
    addi    $t1, $t1, PAINT_SPARE
    lw      $t2, NUM_PAINT
    bgt     $t1, $t2, th_no
    move    $a0, $v0
    jal     path_from_bfs
    li      $t0, KIND_HUNT
    sw      $t0, plan_kind
    jal     steer_start
    j       th_ret

th_no:
    li      $v0, 0
# Edit after qualification 
# cant reach a long trail -> wait until it grows
    lw      $t2, opp_trail_n
    blt     $t2, LONG_TRAIL, th_none
    addi    $t2, $t2, FAR_RETRY
    sw      $t2, far_block

th_none:

th_ret:
    lw      $ra, 0($sp)
    add     $sp, $sp, 4
    jr      $ra

# try_far -> chase an enemy trail over our own land ($v0 = 1 if we go)
try_far:
    sub     $sp, $sp, 4
    sw      $ra, 0($sp)
    li      $v0, 0
    li      $t0, FAR_HUNT
    beq     $t0, $zero, tf_ret
    lw      $t2, opp_trail_n
    blt     $t2, FAR_MIN, tf_ret
    lw      $t0, far_block
    blt     $t2, $t0, tf_ret
    lw      $t0, TRAIL_LENGTH
    bne     $t0, $zero, tf_ret
    lw      $t0, NUM_PAINT
    ble     $t0, PAINT_SPARE, tf_no
    li      $a0, MODE_FAR
    li      $a1, FAR_DIST
    jal     bfs
    blt     $v0, $zero, tf_no
    move    $a0, $v0
    jal     path_from_bfs
    li      $t0, KIND_HUNT
    sw      $t0, plan_kind
    jal     steer_start
    bne     $v0, $zero, tf_ret

tf_no:
    # dont look again until their trail grows
    lw      $t0, opp_trail_n
    addi    $t0, $t0, FAR_RETRY
    sw      $t0, far_block
    li      $v0, 0

tf_ret:
    lw      $ra, 0($sp)
    add     $sp, $sp, 4
    jr      $ra

# bfs($a0 mode, $a1 target tile or distance limit) -> from our tile, $v0 = tile found or -1, bfs_len = distance
# padded map -> tile (x, y) is (y + 1) * 32 + x, border is blocked
bfs:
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
    beq     $s0, MODE_TRANSIT, bf_tconv
    bne     $s0, MODE_ANY, bf_stamp

bf_tconv:
    li      $t0, 30
    div     $s1, $t0
    mflo    $t1
    mfhi    $t2
    addi    $t1, $t1, 1
    sll     $t1, $t1, 5
    add     $s1, $t1, $t2

bf_stamp:
    # new mark for this search -> clear the marks when it wraps
    la      $s2, bfs_base
    lw      $s7, bstamp
    addi    $s7, $s7, 1
    blt     $s7, 256, bf_mark
    addi    $t0, $s2, 2048
    li      $t1, 256

bf_clr:
    sw      $zero, 0($t0)
    addi    $t0, $t0, 4
    addi    $t1, $t1, -1
    bgtz    $t1, bf_clr
    li      $s7, 1

bf_mark:
    sw      $s7, bstamp
    lw      $t0, cur_ty
    addi    $t0, $t0, 1
    sll     $t0, $t0, 5
    lw      $t1, cur_tx
    add     $s5, $t0, $t1
    sw      $s5, bfs_srcp
    add     $t0, $s2, $s5
    sb      $s7, 2048($t0)
    add     $t0, $t0, $s5
    sh      $zero, 3072($t0)
    sh      $s5, 5120($t0)
    sh      $s5, 7168($s2)
    li      $s3, 0
    li      $s4, 1

    # blocked table for this mode
    la      $s6, modetab
    sll     $t0, $s0, 8
    add     $s6, $s6, $t0

bf_pop:
    li      $v0, -1
    bge     $s3, $s4, bf_ret
    sll     $t0, $s3, 1
    add     $t0, $t0, $s2
    lhu     $s5, 7168($t0)
    addi    $s3, $s3, 1
    add     $t0, $s2, $s5
    lbu     $t9, 0($t0)
    add     $t0, $t0, $s5
    lhu     $t8, 3072($t0)

    # did we find the goal
    beq     $s0, MODE_TRANSIT, bf_t_tile
    beq     $s0, MODE_ANY, bf_t_tile
    beq     $t8, $zero, bf_expand
    beq     $s0, MODE_HUNT, bf_t_hunt
    beq     $s0, MODE_FAR, bf_t_hunt
    andi    $t0, $t9, 3
    beq     $t0, 1, bf_found
    beq     $s0, MODE_HOME, bf_expand
    andi    $t0, $t9, 0x0c
    bne     $t0, 4, bf_expand
    bge     $t8, 3, bf_found
    j       bf_expand

bf_t_hunt:
    andi    $t0, $t9, 0x0c
    beq     $t0, 8, bf_found
    bge     $t8, $s1, bf_pop
    j       bf_expand

bf_t_tile:
    beq     $s5, $s1, bf_found

bf_expand:
    addi    $t8, $t8, 1

    # right
    addi    $a0, $s5, 1
    add     $t0, $s2, $a0
    lbu     $t1, 2048($t0)
    beq     $t1, $s7, bv_1
    lbu     $t1, 1024($t0)
    bne     $t1, $zero, bv_1
    lbu     $t1, 0($t0)
    add     $t1, $t1, $s6
    lbu     $t1, 0($t1)
    bne     $t1, $zero, bv_1
    sb      $s7, 2048($t0)
    add     $t0, $t0, $a0
    sh      $t8, 3072($t0)
    sh      $s5, 5120($t0)
    sll     $t1, $s4, 1
    add     $t1, $t1, $s2
    sh      $a0, 7168($t1)
    addi    $s4, $s4, 1

bv_1:
    # left
    addi    $a0, $s5, -1
    add     $t0, $s2, $a0
    lbu     $t1, 2048($t0)
    beq     $t1, $s7, bv_2
    lbu     $t1, 1024($t0)
    bne     $t1, $zero, bv_2
    lbu     $t1, 0($t0)
    add     $t1, $t1, $s6
    lbu     $t1, 0($t1)
    bne     $t1, $zero, bv_2
    sb      $s7, 2048($t0)
    add     $t0, $t0, $a0
    sh      $t8, 3072($t0)
    sh      $s5, 5120($t0)
    sll     $t1, $s4, 1
    add     $t1, $t1, $s2
    sh      $a0, 7168($t1)
    addi    $s4, $s4, 1

bv_2:
    # down
    addi    $a0, $s5, 32
    add     $t0, $s2, $a0
    lbu     $t1, 2048($t0)
    beq     $t1, $s7, bv_3
    lbu     $t1, 1024($t0)
    bne     $t1, $zero, bv_3
    lbu     $t1, 0($t0)
    add     $t1, $t1, $s6
    lbu     $t1, 0($t1)
    bne     $t1, $zero, bv_3
    sb      $s7, 2048($t0)
    add     $t0, $t0, $a0
    sh      $t8, 3072($t0)
    sh      $s5, 5120($t0)
    sll     $t1, $s4, 1
    add     $t1, $t1, $s2
    sh      $a0, 7168($t1)
    addi    $s4, $s4, 1

bv_3:
    # up
    addi    $a0, $s5, -32
    add     $t0, $s2, $a0
    lbu     $t1, 2048($t0)
    beq     $t1, $s7, bv_4
    lbu     $t1, 1024($t0)
    bne     $t1, $zero, bv_4
    lbu     $t1, 0($t0)
    add     $t1, $t1, $s6
    lbu     $t1, 0($t1)
    bne     $t1, $zero, bv_4
    sb      $s7, 2048($t0)
    add     $t0, $t0, $a0
    sh      $t8, 3072($t0)
    sh      $s5, 5120($t0)
    sll     $t1, $s4, 1
    add     $t1, $t1, $s2
    sh      $a0, 7168($t1)
    addi    $s4, $s4, 1

bv_4:
    j       bf_pop

bf_found:
    sw      $t8, bfs_len
    srl     $t0, $s5, 5
    addi    $t0, $t0, -1
    mul     $t0, $t0, 30
    andi    $t1, $s5, 31
    add     $v0, $t0, $t1

bf_ret:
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

# path_from_bfs($a0 goal tile) -> way points from our tile to the goal
path_from_bfs:
    sub     $sp, $sp, 16
    sw      $ra, 0($sp)
    sw      $s0, 4($sp)
    sw      $s1, 8($sp)
    sw      $s2, 12($sp)

    # goal on the padded map
    li      $t0, 30
    div     $a0, $t0
    mflo    $t1
    mfhi    $t2
    addi    $t1, $t1, 1
    sll     $t1, $t1, 5
    add     $a0, $t1, $t2
    la      $s2, bfs_base

    # walk back to the start
    li      $s0, 0
    lw      $t1, bfs_srcp

pf_back:
    sll     $t0, $s0, 2
    sw      $a0, pf_buf($t0)
    addi    $s0, $s0, 1
    beq     $a0, $t1, pf_fwd
    bge     $s0, 900, pf_fwd
    sll     $t0, $a0, 1
    add     $t0, $t0, $s2
    lhu     $a0, 5120($t0)
    j       pf_back

pf_fwd:
    sw      $zero, wp_n
    sub     $s1, $s0, 1
    sll     $t0, $s1, 2
    lw      $a0, pf_buf($t0)
    jal     wp_add_pad

    # only keep the turns
    sub     $s1, $s0, 2

pf_turn:
    blt     $s1, 1, pf_last
    sll     $t0, $s1, 2
    addi    $t6, $t0, 4
    addi    $t7, $t0, -4
    lw      $t1, pf_buf($t0)
    lw      $t2, pf_buf($t6)
    lw      $t3, pf_buf($t7)
    sub     $t4, $t1, $t2
    sub     $t5, $t3, $t1
    beq     $t4, $t5, pf_turn_next
    move    $a0, $t1
    jal     wp_add_pad

pf_turn_next:
    sub     $s1, $s1, 1
    j       pf_turn

pf_last:
    lw      $a0, pf_buf
    jal     wp_add_pad
    lw      $ra, 0($sp)
    lw      $s0, 4($sp)
    lw      $s1, 8($sp)
    lw      $s2, 12($sp)
    add     $sp, $sp, 16
    jr      $ra

# wp_add_pad($a0 padded map index)
wp_add_pad:
    srl     $a1, $a0, 5
    addi    $a1, $a1, -1
    andi    $a0, $a0, 31
    j       wp_add

# wp_add($a0 x, $a1 y) -> adds a way point, skips repeats
wp_add:
    lw      $t0, wp_n
    bge     $t0, WP_MAX, wa_ret
    beq     $t0, $zero, wa_put
    sll     $t1, $t0, 2
    addi    $t4, $t1, -4
    lw      $t2, wp_x($t4)
    lw      $t3, wp_y($t4)
    bne     $t2, $a0, wa_put
    beq     $t3, $a1, wa_ret

wa_put:
    sll     $t1, $t0, 2
    sw      $a0, wp_x($t1)
    sw      $a1, wp_y($t1)
    addi    $t0, $t0, 1
    sw      $t0, wp_n

wa_ret:
    jr      $ra

### fast puzzle solver -> chase the lights down, then solve the first row
.text
# fast_solve($a0 puzzle, $a1 solution) -> $v0 = 1 if solved
fast_solve:
    sub     $sp, $sp, 28
    sw      $ra, 0($sp)
    sw      $s0, 4($sp)
    sw      $s1, 8($sp)
    sw      $s2, 12($sp)
    sw      $s3, 16($sp)
    sw      $s4, 20($sp)
    sw      $s5, 24($sp)
    move    $s0, $a0
    move    $s1, $a1
    lw      $s2, 4($s0)
    lw      $s3, 8($s0)
    lw      $t0, 0($s0)
    sub     $t0, $t0, 1
    mul     $t0, $t0, $s2
    la      $s4, fs_work
    add     $s4, $s4, $t0

    # chase with an empty first row
    jal     fs_clear_x
    move    $a0, $s0
    move    $a1, $s1
    la      $a2, fs_x
    jal     chase
    li      $t0, 0

fs_r0:
    bge     $t0, $s2, fs_cols
    add     $t1, $s4, $t0
    lbu     $t2, 0($t1)
    la      $t3, fs_res0
    add     $t3, $t3, $t0
    sb      $t2, 0($t3)
    beq     $t2, $zero, fs_r0_z
    sub     $t2, $s3, $t2

fs_r0_z:
    la      $t3, fs_mat
    sll     $t4, $t0, 3
    add     $t3, $t3, $t4
    add     $t3, $t3, $s2
    sb      $t2, 0($t3)
    addi    $t0, $t0, 1
    j       fs_r0

fs_cols:
    li      $s5, 0

fs_col_loop:
    bge     $s5, $s2, fs_gauss
    jal     fs_clear_x
    la      $t0, fs_x
    add     $t0, $t0, $s5
    li      $t1, 1
    sb      $t1, 0($t0)
    move    $a0, $s0
    move    $a1, $s1
    la      $a2, fs_x
    jal     chase
    li      $t0, 0

fs_col_fill:
    bge     $t0, $s2, fs_col_next
    add     $t1, $s4, $t0
    lbu     $t2, 0($t1)
    la      $t3, fs_res0
    add     $t3, $t3, $t0
    lbu     $t3, 0($t3)
    sub     $t2, $t2, $t3
    bge     $t2, $zero, fs_col_pos
    add     $t2, $t2, $s3

fs_col_pos:
    la      $t3, fs_mat
    sll     $t4, $t0, 3
    add     $t3, $t3, $t4
    add     $t3, $t3, $s5
    sb      $t2, 0($t3)
    addi    $t0, $t0, 1
    j       fs_col_fill

fs_col_next:
    addi    $s5, $s5, 1
    j       fs_col_loop

fs_gauss:
    move    $a0, $s2
    move    $a1, $s3
    jal     gauss
    move    $a0, $s0
    move    $a1, $s1
    la      $a2, fs_x
    jal     chase

    # last row has to be all off
    li      $v0, 1
    li      $t0, 0

fs_check:
    bge     $t0, $s2, fs_done
    add     $t1, $s4, $t0
    lbu     $t2, 0($t1)
    bne     $t2, $zero, fs_fail
    addi    $t0, $t0, 1
    j       fs_check

fs_fail:
    li      $v0, 0

fs_done:
    lw      $ra, 0($sp)
    lw      $s0, 4($sp)
    lw      $s1, 8($sp)
    lw      $s2, 12($sp)
    lw      $s3, 16($sp)
    lw      $s4, 20($sp)
    lw      $s5, 24($sp)
    add     $sp, $sp, 28
    jr      $ra

fs_clear_x:
    la      $t0, fs_x
    sw      $zero, 0($t0)
    sw      $zero, 4($t0)
    jr      $ra

# chase($a0 puzzle, $a1 solution, $a2 first row) -> press each row to clear the row above it
chase:
    lw      $t0, 0($a0)
    lw      $t1, 4($a0)
    lw      $t2, 8($a0)
    mul     $t3, $t0, $t1
    addi    $t4, $a0, 12
    la      $t5, fs_work
    li      $t6, 0

ch_copy:
    bge     $t6, $t3, ch_start
    add     $t7, $t4, $t6
    lbu     $t8, 0($t7)
    add     $t7, $t5, $t6
    sb      $t8, 0($t7)
    addi    $t6, $t6, 1
    j       ch_copy

ch_start:
    li      $t6, 0
    li      $t7, 0
    li      $t8, 0

ch_cell:
    bge     $t6, $t3, ch_done
    bne     $t7, $zero, ch_below
    add     $t4, $a2, $t8
    lbu     $t4, 0($t4)
    j       ch_have

ch_below:
    sub     $t4, $t6, $t1
    add     $t4, $t5, $t4
    lbu     $t4, 0($t4)
    beq     $t4, $zero, ch_have
    sub     $t4, $t2, $t4

ch_have:
    add     $t9, $a1, $t6
    sb      $t4, 0($t9)
    beq     $t4, $zero, ch_next

    # center
    add     $t9, $t5, $t6
    lbu     $v0, 0($t9)
    add     $v0, $v0, $t4
    blt     $v0, $t2, ch_m0
    sub     $v0, $v0, $t2

ch_m0:
    sb      $v0, 0($t9)

    # up
    beq     $t7, $zero, ch_n1
    sub     $v1, $t9, $t1
    lbu     $v0, 0($v1)
    add     $v0, $v0, $t4
    blt     $v0, $t2, ch_m1
    sub     $v0, $v0, $t2

ch_m1:
    sb      $v0, 0($v1)

ch_n1:
    # down
    addi    $v1, $t7, 1
    bge     $v1, $t0, ch_n2
    add     $v1, $t9, $t1
    lbu     $v0, 0($v1)
    add     $v0, $v0, $t4
    blt     $v0, $t2, ch_m2
    sub     $v0, $v0, $t2

ch_m2:
    sb      $v0, 0($v1)

ch_n2:
    # left
    beq     $t8, $zero, ch_n3
    addi    $v1, $t9, -1
    lbu     $v0, 0($v1)
    add     $v0, $v0, $t4
    blt     $v0, $t2, ch_m3
    sub     $v0, $v0, $t2

ch_m3:
    sb      $v0, 0($v1)

ch_n3:
    # right
    addi    $v1, $t8, 1
    bge     $v1, $t1, ch_next
    addi    $v1, $t9, 1
    lbu     $v0, 0($v1)
    add     $v0, $v0, $t4
    blt     $v0, $t2, ch_m4
    sub     $v0, $v0, $t2

ch_m4:
    sb      $v0, 0($v1)

ch_next:
    addi    $t6, $t6, 1
    addi    $t8, $t8, 1
    blt     $t8, $t1, ch_cell
    li      $t8, 0
    addi    $t7, $t7, 1
    j       ch_cell

ch_done:
    jr      $ra

# gauss($a0 n, $a1 colors) -> solves fs_mat into fs_x (column n is the right side)
gauss:
    move    $t8, $a0
    move    $t9, $a1
    li      $t0, 0
    li      $t1, 0

g_col:
    bge     $t1, $t8, g_back
    la      $t2, fs_piv
    add     $t2, $t2, $t1
    li      $t3, 255
    sb      $t3, 0($t2)
    bge     $t0, $t8, g_next_col
    move    $t2, $t0

g_find:
    bge     $t2, $t8, g_next_col
    la      $t3, fs_mat
    sll     $t4, $t2, 3
    add     $t3, $t3, $t4
    add     $t3, $t3, $t1
    lbu     $t4, 0($t3)
    bne     $t4, $zero, g_found
    addi    $t2, $t2, 1
    j       g_find

g_found:
    # swap rows $t2 and $t0
    la      $t3, fs_mat
    sll     $t4, $t2, 3
    add     $t4, $t3, $t4
    sll     $t5, $t0, 3
    add     $t5, $t3, $t5
    lw      $t6, 0($t4)
    lw      $t7, 0($t5)
    sw      $t6, 0($t5)
    sw      $t7, 0($t4)
    lw      $t6, 4($t4)
    lw      $t7, 4($t5)
    sw      $t6, 4($t5)
    sw      $t7, 4($t4)

    # scale pivot row -> 1 and 2 are their own inverse mod 2 and 3
    add     $t6, $t5, $t1
    lbu     $t6, 0($t6)
    li      $t2, 0

g_scale:
    bgt     $t2, $t8, g_elim
    add     $t3, $t5, $t2
    lbu     $t4, 0($t3)
    mul     $t4, $t4, $t6
    rem     $t4, $t4, $t9
    sb      $t4, 0($t3)
    addi    $t2, $t2, 1
    j       g_scale

g_elim:
    li      $t2, 0

g_er:
    bge     $t2, $t8, g_mark
    beq     $t2, $t0, g_er_next
    la      $t3, fs_mat
    sll     $t4, $t2, 3
    add     $t3, $t3, $t4
    add     $t4, $t3, $t1
    lbu     $t7, 0($t4)
    beq     $t7, $zero, g_er_next
    sub     $t7, $t9, $t7
    li      $a2, 0

g_ek:
    bgt     $a2, $t8, g_er_next
    add     $a3, $t5, $a2
    lbu     $v0, 0($a3)
    mul     $v0, $v0, $t7
    add     $a3, $t3, $a2
    lbu     $v1, 0($a3)
    add     $v0, $v0, $v1
    rem     $v0, $v0, $t9
    sb      $v0, 0($a3)
    addi    $a2, $a2, 1
    j       g_ek

g_er_next:
    addi    $t2, $t2, 1
    j       g_er

g_mark:
    la      $t2, fs_piv
    add     $t2, $t2, $t1
    sb      $t0, 0($t2)
    addi    $t0, $t0, 1

g_next_col:
    addi    $t1, $t1, 1
    j       g_col

g_back:
    li      $t1, 0

g_x:
    bge     $t1, $t8, g_done
    la      $t2, fs_piv
    add     $t2, $t2, $t1
    lbu     $t3, 0($t2)
    li      $t4, 0
    beq     $t3, 255, g_xset
    la      $t5, fs_mat
    sll     $t6, $t3, 3
    add     $t5, $t5, $t6
    add     $t5, $t5, $t8
    lbu     $t4, 0($t5)

g_xset:
    la      $t2, fs_x
    add     $t2, $t2, $t1
    sb      $t4, 0($t2)
    addi    $t1, $t1, 1
    j       g_x

g_done:
    jr      $ra

### interrupt handler -> calls into the brain code
.kdata
chunk_ih:                .space 96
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
    sw      $t6, 40($k0)
    sw      $t7, 44($k0)
    sw      $t8, 48($k0)
    sw      $t9, 52($k0)
    sw      $a1, 56($k0)
    sw      $a2, 60($k0)
    sw      $a3, 64($k0)
    sw      $v1, 68($k0)
    sw      $ra, 72($k0)
    sw      $sp, 76($k0)

    mfhi    $t0
    sw      $t0, 32($k0)
    mflo    $t0
    sw      $t0, 36($k0)

    # brain code gets its own stack
    la      $sp, kstack_top

    mfc0    $k0, $13
    srl     $a0, $k0, 2
    and     $a0, $a0, 0xf
    bne     $a0, 0, non_intrpt

interrupt_dispatch:
    mfc0    $k0, $13
    and     $k0, $k0, 0xbc00
    beq     $k0, 0, done

    and     $a0, $k0, REQUEST_PUZZLE_INT_MASK
    bne     $a0, 0, request_puzzle_interrupt

    and     $a0, $k0, TRAIL_CANCELLED_INT_MASK
    bne     $a0, 0, trail_cancelled_interrupt

    and     $a0, $k0, TERRITORY_DISCONNECTED_INT_MASK
    bne     $a0, 0, territory_disconnected_interrupt

    and     $a0, $k0, BONK_INT_MASK
    bne     $a0, 0, bonk_interrupt

    and     $a0, $k0, TIMER_INT_MASK
    bne     $a0, 0, timer_interrupt

    li      $v0, SYSCALL_PRINT_STRING
    la      $a0, unhandled_str
    syscall
    j       done

bonk_interrupt:
    sw      $0, BONK_ACK
    li      $t0, 1
    sb      $t0, has_bonked
    la      $t0, brain_bonk
    jalr    $t0
    j       interrupt_dispatch

timer_interrupt:
    sw      $0, TIMER_ACK
    la      $t0, brain_timer
    jalr    $t0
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
    la      $t0, brain_cancel
    jalr    $t0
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
    lw      $t6, 40($k0)
    lw      $t7, 44($k0)
    lw      $t8, 48($k0)
    lw      $t9, 52($k0)
    lw      $a1, 56($k0)
    lw      $a2, 60($k0)
    lw      $a3, 64($k0)
    lw      $v1, 68($k0)
    lw      $ra, 72($k0)
    lw      $sp, 76($k0)

.set noat
    move    $at, $k1
.set at
    eret