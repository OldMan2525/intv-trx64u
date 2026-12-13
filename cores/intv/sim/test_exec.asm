; A stand-in EXEC for the system bench (tb_intv.cpp): no Mattel code. It reads the cartridge's first word at $5000 (the
; cartridge in the DDR2 through intv_mem) and writes it to the STIC's border colour, and keeps the display enabled.
        ROMW    10
        ORG     $1000
start:  MVII    #$5000, R4
loop:   MVI@    R4, R0
        SUBI    #1, R4
        MVO     R0, $002C
        MVO     R0, $0020
        B       loop
