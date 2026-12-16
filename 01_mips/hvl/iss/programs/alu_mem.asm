# Program 1: ALU and memory instructions
# add, sub, and, or, slt, sw, lw; ADD forwarding and a load-use stall
addi $1, $0, 12
addi $2, $0, 5
add  $3, $1, $2        # 17, both operands forwarded
sub  $4, $1, $2        # 7
and  $5, $1, $2        # 4
or   $6, $1, $2        # 13
slt  $7, $2, $1        # 1
sw   $3, 0x40($0)
sw   $4, 0x44($0)
lw   $5, 0x40($0)      # 17
add  $6, $5, $7        # 18, load-use
sw   $6, 0x48($0)
sw   $5, 0x4C($0)
addi $1, $0, 0x1234    # trick-box store ends the simulation
sw   $1, 0xFC($0)
