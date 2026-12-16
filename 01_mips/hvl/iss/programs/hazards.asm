# Program 3: data hazards
# back-to-back dependencies, store then load to the same address,
# load-use, and a branch that depends on a load
addi $1, $0, 3
addi $2, $0, 4
add  $3, $1, $2        # 7
add  $4, $3, $1        # 10, forwarded from M
add  $5, $3, $4        # 17, forwarded from W and M
and  $6, $5, $4        # 0, AND stalls on the ADD
sw   $5, 0x50($0)
lw   $7, 0x50($0)      # 17, store then load to the same address
add  $1, $7, $7        # 34, load-use
sw   $1, 0x54($0)
lw   $2, 0x54($0)
beq  $2, $1, t1        # depends on the load; taken
sw   $0, 0x54($0)      # flushed
t1:
or   $3, $2, $6        # 34
sw   $3, 0x58($0)
addi $1, $0, 0x1234    # trick-box store ends the simulation
sw   $1, 0xFC($0)
