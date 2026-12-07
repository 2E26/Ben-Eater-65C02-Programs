; ---------------------------------------------------------------------------------------------------------------------------------------------------
; LCDinit.asm
; 14 August 2026
; Jonathan Edwards
; 
; Explores basic functions to make the 6502 microprocessor interface with the VIA and the LCD display
; Intended for compilation through VASM and execution on the Ben Eater computer using a WD65C02 microprocessor
; RAM = 0000 - 3FFF; ROM = 8000 - FFFF; VIA = 6000-7FFF
;
; ---------------------------------------------------------------------------------------------------------------------------------------------------

; ---------------------------------------------------------------------------------------------------------------------------------------------------
; constant declaration
;
; ---------------------------------------------------------------------------------------------------------------------------------------------------

ROM_Start       equ     $8000
ROM_Text        equ     $A000
ROM_Vectors     equ     $FFFA

PORTA           equ     $6001
PORTB           equ     $6000
DDRA            equ     $6003
DDRB            equ     $6002

lcd_Row1        equ     $00
lcd_Row2        equ     $40
lcd_FunctSet    equ     $38
lcd_DispOn      equ     $0C
lcd_EntryMode   equ     $06
lcd_ClearScn    equ     $01

BarChar         equ     $FF

; variables - starting at ZP-E0 we have 32 bytes to store functional variables

ScreenPos       equ     $E0
DelayCount1     equ     $E1
DelayCount2     equ     $E2
LCD_Status      equ     $E3
StringPtrL      equ     $E4
StringPtrH      equ     $E5
LoadingCount    equ     $E6

    ORG ROM_Start

ROM_ID:
    byte    "6502"

reset:
    sei                                                        ; disable maskable interrupts
    cld                                                        ; decimal mode off
    ldx     #$FF                                               ; initialize stack pointer to FF
    txs

    lda     #$FF                                               ; set all pins of port B to output
    sta     DDRB
    lda     #$E0                                               ; set top three pins of port A to output, rest to input
    sta     DDRA

    lda     #$00                                               ; clear every memory byte that we are planning to use
    sta     ScreenPos
    sta     DelayCount1
    sta     DelayCount2
    sta     LCD_Status
    sta     LoadingCount

    lda     #$14                                               ; delay 20 mS before starting to do anything with the LCD
    sta     DelayCount1
    jsr     delay_ms
    jsr     lcd_init

main:

    lda     #<Msg1                                             ; load the low and high byte of Msg1 address into memory
    sta     StringPtrL                                         ; and print it to the LCD screen
    lda     #>Msg1
    sta     StringPtrH
    jsr     lcd_string
    lda     #$40
    sta     ScreenPos
    jsr     lcd_locate

loop:
    lda     #BarChar                                           ; get whatever character we want to represent our loading bar
    jsr     lcd_print                                          ; print it on the LCD
    lda     #$FA                                               ; load 250 mS into the Delay 1 loop
    sta     DelayCount1                                        ; and delay that many times   
    jsr     delay_ms
    inc     LoadingCount                                       ; use a separate variable to handle tracking the loading
    lda     LoadingCount                                       ; bar position. Overflow when it reaches 16.
    cmp     #$10
    bne     loop                                               ; if not, loop around
    lda     #$40                                               ; if so, return to the beginning of the screen
    sta     ScreenPos
    jsr     lcd_locate
loop_1:
    lda     #$20
    jsr     lcd_print
    dec     LoadingCount
    bne     loop_1
    lda     #$40
    sta     ScreenPos
    jsr     lcd_locate
    lda     #$FA
    sta     DelayCount1
    jsr     delay_ms
    jmp     loop


; ---------------------------------------------------------------------------------------------------------------------------------------------------
; lcd subroutines
;
; VIA PORTA is (7) Enable (6) Read/WriteB (5) Register Select
; VIA PORTB is connected to data bus.
;
; ---------------------------------------------------------------------------------------------------------------------------------------------------

lcd_init:
    ; runs three commands to set up the LCD module for use.
    lda     #lcd_FunctSet                                      ; set function of LCD module - 8 bit commands, 2 line display, 5x8 characters
    sta     PORTB                                              ; send it to PORTB
    jsr     lcd_command                                        ; click the switch to put data onto the LCD
    jsr     lcd_wait
    lda     #lcd_DispOn                                        ; set display on, cursor off, no blinking
    sta     PORTB
    jsr     lcd_command
    jsr     lcd_wait
    lda     #lcd_EntryMode                                     ; set address incrementing, screen not shifting
    sta     PORTB
    jsr     lcd_command
    jsr     lcd_wait
    lda     #$80                                               ; send command to set DDRAM address to $00, also enabling writes to go to
    sta     PORTB                                              ; DDRAM instead of CGRAM
    jsr     lcd_command
    jsr     lcd_wait
    lda     #$00
    sta     ScreenPos
    jsr     lcd_clear
    rts

lcd_print:
    ; writes byte from A register to current address on LCD
    ; increments an internal counter that tracks where the next character is
    ; and wraps around if we reach the end of the line.
    pha
    jsr     lcd_wait
    pla
    sta     PORTB
    jsr     lcd_data                                           ; trigger LCD to accept byte in PORTB
    inc     ScreenPos                                          ; track the screen position
lcd_print_endline_1:
    lda     #$10
    cmp     ScreenPos
    bne     lcd_print_endline_2
    lda     #$40
    sta     ScreenPos
    jsr     lcd_locate
    jmp     lcd_print_finish
lcd_print_endline_2:
    lda     #$50
    cmp     ScreenPos
    bne     lcd_print_finish
    lda     #$00
    sta     ScreenPos
    jsr     lcd_locate
lcd_print_finish:
    rts

lcd_clear:
    ; uses an HD44780 command to clear the screen and return the cursor to the starting point
    jsr     lcd_wait
    lda     #lcd_ClearScn                                      ; send command to clear the screen
    sta     PORTB
    jsr     lcd_command
    lda     #$00                                               ; set the cursor to the starting point
    sta     ScreenPos
    rts

lcd_wait:
    ; read the LCD status register until the busy flag indicates the LCD is ready to receive commands
    lda     #$00
    sta     DDRB
lcd_wait_loop:
    lda     PORTA                                              ; get contents of PORTA
    and     #%01011111                                         ; clear E and RS
    ora     #%01000000                                         ; ensure RW is set
    sta     PORTA
    nop
    ora     #%10000000                                         ; set E
    sta     PORTA
    lda     PORTB                                              ; read PORTB (busy flag and address counter)
    sta     LCD_Status                                         ; store it in memory
    nop
    lda     PORTA
    and     #%01111111                                         ; clear E
    sta     PORTA
    nop
    lda     LCD_Status                                         ; retrieve the status register byte from memory
    and     #%10000000                                         ; clear out all but the top bit
    bne     lcd_wait_loop                                      ; read the status byte until bit 7 is 0.
lcd_wait_done:
    lda     #$FF                                               ; set PORTB back to output
    sta     DDRB
    rts

lcd_command:
    ; sets RW and RS low, waits a tick, and clicks Enable high then low. Used to send commands to the LCD
    lda     PORTA                                              ; get whatever is in PORTA
    and     #%00011111                                         ; clear E, RW, and RS
    sta     PORTA                                              ; store the configuration bits in PORTA
    nop                                                        ; wait a couple of microseconds
    ora     #%10000000                                         ; set bit 7 of PORTA
    sta     PORTA
    nop                                                        ; wait again
    and     #%01111111                                         ; clear bit 7
    sta     PORTA                                              ; store command byte in PORTA
    nop                                                        ; one more time before returning
    rts

lcd_data:
    ; sets RW low and RS high, waits a tick, and clicks Enable high then low. Used to send data to the LCD
    lda     PORTA                                              ; read PORTA
    and     #%00111111                                         ; clear E and RW
    ora     #%00100000                                         ; ensure RS is set
    sta     PORTA
    nop
    ora     #%10000000                                         ; set E
    sta     PORTA
    nop
    and     #%01111111                                         ; clear E
    sta     PORTA
    nop
    rts

lcd_locate:
    ; changes the address to which the next character will be printed
    ; depends on a valid LCD address being located in ScreenPos ($00E0)
    ; 
    ; on a 16 x 2 line LCD, line 1 starts at $00 and line 2 starts at $40
    ; the rest of the display memory is for characters visible on screen
    ; or characters that can be scrolled on screen should that option
    ; be enabled.
    ;
    jsr     lcd_wait
    lda     ScreenPos                                          ; get the current screen position
    ora     #%10000000                                         ; enable bit 7
    sta     PORTB                                              ; pop it into PORTB for output
    jsr     lcd_command
    rts

lcd_string:
    ; writes a string of ASCII characters from memory, stops when we reach the null character.
    ; sets Y to 0 to act as an offset counter. Also stops if Y rolls over to 0x00.
    ldy     #$00
lcd_string_loop:
    lda     (StringPtrL), Y
    beq     lcd_string_done
    jsr     lcd_print
    iny
    bne     lcd_string_loop
lcd_string_done:    
    rts

; ---------------------------------------------------------------------------------------------------------------------------------------------------
; functional subroutines
;
; ---------------------------------------------------------------------------------------------------------------------------------------------------

delay_ms:
    ; counts down to waste time and cause a delay. Set DelayCount1 to the number of milliseconds for delay before calling.
    ;
    ; Memory: DelayCount1, DelayCount2
    pha
    lda     DelayCount1
    beq     delay_ms_3
delay_ms_1:
    lda     #$7B
    sta     DelayCount2
    nop
    nop
delay_ms_2:
    dec     DelayCount2
    bne     delay_ms_2
    dec     DelayCount1
    bne     delay_ms_1
delay_ms_3:
    pla
    rts

; ---------------------------------------------------------------------------------------------------------------------------------------------------
; interrupt handlers
;
; ---------------------------------------------------------------------------------------------------------------------------------------------------

nmi:
            rti

irq:
            rti

; ---------------------------------------------------------------------------------------------------------------------------------------------------
; text data
;
; ---------------------------------------------------------------------------------------------------------------------------------------------------

    ORG ROM_Text

Msg1    byte    "CATGACATING...", $00

; ---------------------------------------------------------------------------------------------------------------------------------------------------
; hardware vectors
;
; ---------------------------------------------------------------------------------------------------------------------------------------------------

    ORG ROM_Vectors

    word    nmi
    word    reset
    word    irq

END
