# Program 2: branches
# loop with a backward BEQ (sum 5+4+3+2+1), forward BEQ taken and not taken
addi $1, $0, 5         # counter
addi $2, $0, 0         # sum
addi $3, $0, 1         # step
loop:
beq  $1, $0, done      # not taken 5 times, then taken
add  $2, $2, $1
sub  $1, $1, $3
beq  $0, $0, loop      # always taken (backward)
done:
sw   $2, 0x40($0)      # 15
addi $4, $0, 15
beq  $2, $4, skip      # taken: the store below is flushed
sw   $0, 0x40($0)
skip:
addi $5, $0, 1
beq  $2, $5, end       # not taken: the store below runs
sw   $5, 0x44($0)
end:
addi $1, $0, 0x1234    # trick-box store ends the simulation
sw   $1, 0xFC($0)
