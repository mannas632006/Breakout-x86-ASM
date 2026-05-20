; ------------------------------------------------------------
; BREAKOUT-STYLE GAME - NASM / DOSBox / 16-bit .COM
; ------------------------------------------------------------
; Build:
;   nasm breakout.asm -f bin -o breakout.com
;
; Run inside DOSBox:
;   breakout.com
; ------------------------------------------------------------

BITS 16
org  100h

; ------------------ CONSTANTS --------------------------------

BRICK_ROWS       equ 4
BRICK_COLS       equ 20
BRICK_WIDTH      equ 3
BRICK_TOTAL      equ BRICK_ROWS*BRICK_COLS

BRICKS_TOP_ROW   equ 3           ; screen row where brick row 0 starts
BRICKS_LEFT_COL  equ 5           ; screen column where brick col 0 starts
BRICKS_RIGHT_COL equ BRICKS_LEFT_COL + BRICK_COLS*BRICK_WIDTH - 1

PADDLE_ROW       equ 22
PADDLE_WIDTH     equ 9

BALL_CHAR        equ 'O'
PADDLE_CHAR      equ '='
BRICK_CHAR       equ '#'

COLOR_TEXT       equ 07h
COLOR_BRICK      equ 0Eh
COLOR_PADDLE     equ 1Fh
COLOR_BALL       equ 0Fh

INITIAL_LIVES    equ 3

; ------------------ CODE START -------------------------------

start:
    ; set up DS = CS
    mov ax, cs
    mov ds, ax

    ; set text mode 80x25 color
    mov ax, 0003h
    int 10h

    call ClearScreen
    call WelcomeScreen

    ; if user pressed ESC in WelcomeScreen, it jumps to ExitProgram

    call InitGame
    call GameLoop

ExitProgram:
    ; restore text mode (already 03h, but do it cleanly)
    mov ax, 0003h
    int 10h

    mov ax, 4C00h
    int 21h

; ------------------ GENERAL UTILITIES ------------------------

; DrawChar:
;   Input:
;     DH = row (0..24)
;     DL = col (0..79)
;     AL = character
;     BL = attribute (color)
DrawChar:
    push ax
    push bx
    push cx
    push dx

    mov ah, 02h        ; set cursor position
    xor bh, bh
    int 10h

    mov ah, 09h        ; write character and attribute
    mov cx, 1
    int 10h

    pop dx
    pop cx
    pop bx
    pop ax
    ret

; PrintStringAt:
;   Input:
;     DS:DX = '$'-terminated string
;     DH = row, DL = col
;   Uses DOS int21/09h
PrintStringAt:
    push ax
    push bx
    push cx
    push dx

    ; set cursor
    mov ah, 02h
    xor bh, bh
    int 10h

    mov ah, 09h
    int 21h

    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ClearScreen:
ClearScreen:
    mov ah, 06h      ; scroll up
    xor al, al       ; clear entire window
    xor cx, cx       ; top-left  (row=0,col=0)
    mov dx, 184Fh    ; bottom-right (row=24,col=79)
    mov bh, COLOR_TEXT
    int 10h
    ret

; SimpleDelay:
;   crude delay loop to slow down ball
SimpleDelay:
    push ax
    push cx
    push dx

    mov cx, 120
DelayOuter:
    mov dx, 4000
DelayInner:
    dec dx
    jnz DelayInner
    loop DelayOuter

    pop dx
    pop cx
    pop ax
    ret

; Beep:
;   Use BIOS teletype to print BEL character (ASCII 7)
Beep:
    push ax
    push bx
    push cx
    push dx

    mov ah, 0Eh
    mov al, 7
    xor bh, bh
    mov bl, COLOR_TEXT
    int 10h

    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ------------------ WELCOME / END SCREENS --------------------

WelcomeScreen:
    call ClearScreen

    ; Title
    mov dx, msgTitle
    mov dh, 5
    mov dl, 25
    call PrintStringAt

    ; Instructions
    mov dx, msgRules1
    mov dh, 8
    mov dl, 10
    call PrintStringAt

    mov dx, msgRules2
    mov dh, 10
    mov dl, 10
    call PrintStringAt

    mov dx, msgRules3
    mov dh, 12
    mov dl, 10
    call PrintStringAt

    mov dx, msgControls
    mov dh, 14
    mov dl, 10
    call PrintStringAt

    mov dx, msgStart
    mov dh, 18
    mov dl, 10
    call PrintStringAt

WaitKeyWelcome:
    mov ah, 00h
    int 16h           ; wait for key

    cmp al, 1Bh       ; ESC
    je ExitProgram

    cmp al, 0Dh       ; Enter
    je WelcomeDone

    jmp WaitKeyWelcome

WelcomeDone:
    ret

WinScreen:
    call ClearScreen

    mov dx, msgWin
    mov dh, 10
    mov dl, 25
    call PrintStringAt

    mov dx, msgFinalScore
    mov dh, 12
    mov dl, 25
    call PrintStringAt

    call DrawScoreDigits

    mov dx, msgPressAny
    mov dh, 16
    mov dl, 20
    call PrintStringAt

    mov ah, 00h
    int 16h
    ret

GameOverScreen:
    call ClearScreen

    mov dx, msgGameOver
    mov dh, 10
    mov dl, 25
    call PrintStringAt

    mov dx, msgFinalScore
    mov dh, 12
    mov dl, 25
    call PrintStringAt

    call DrawScoreDigits

    mov dx, msgPressAny
    mov dh, 16
    mov dl, 20
    call PrintStringAt

    mov ah, 00h
    int 16h
    ret

; ------------------ SCORE & LIVES ----------------------------

; UpdateScoreOnBrickHit:
;   increments score by 1 point
UpdateScoreOnBrickHit:
    inc byte [score_ones]
    cmp byte [score_ones], 10
    jb  USDone
    mov byte [score_ones], 0
    inc byte [score_tens]
    cmp byte [score_tens], 10
    jb  USDone
    mov byte [score_tens], 0
    inc byte [score_hundreds]
    cmp byte [score_hundreds], 10
    jb  USDone
    mov byte [score_hundreds], 0
    inc byte [score_thousands]
USDone:
    ret

; DrawScoreboard:
;   Prints "Score: xxxx  Lives: x" on row 0
DrawScoreboard:
    ; "Score: "
    mov dh, 0
    mov dl, 0
    mov al, 'S'
    mov bl, COLOR_TEXT
    call DrawChar
    mov dl, 1
    mov al, 'c'
    call DrawChar
    mov dl, 2
    mov al, 'o'
    call DrawChar
    mov dl, 3
    mov al, 'r'
    call DrawChar
    mov dl, 4
    mov al, 'e'
    call DrawChar
    mov dl, 5
    mov al, ':'
    call DrawChar
    mov dl, 6
    mov al, ' '
    call DrawChar

    ; Score digits (thousands..ones)
    call DrawScoreDigits

    ; "  Lives: "
    mov dh, 0
    mov dl, 16
    mov al, 'L'
    call DrawChar
    mov dl, 17
    mov al, 'i'
    call DrawChar
    mov dl, 18
    mov al, 'v'
    call DrawChar
    mov dl, 19
    mov al, 'e'
    call DrawChar
    mov dl, 20
    mov al, 's'
    call DrawChar
    mov dl, 21
    mov al, ':'
    call DrawChar
    mov dl, 22
    mov al, ' '
    call DrawChar

    ; lives digit
    mov dh, 0
    mov dl, 23
    mov al, [lives]
    add al, '0'
    mov bl, COLOR_TEXT
    call DrawChar

    ret

; DrawScoreDigits:
;   prints score digits at row 0, cols 7-10
DrawScoreDigits:
    mov dh, 0
    mov bl, COLOR_TEXT

    mov dl, 7
    mov al, [score_thousands]
    add al, '0'
    call DrawChar

    mov dl, 8
    mov al, [score_hundreds]
    add al, '0'
    call DrawChar

    mov dl, 9
    mov al, [score_tens]
    add al, '0'
    call DrawChar

    mov dl, 10
    mov al, [score_ones]
    add al, '0'
    call DrawChar

    ret

; ------------------ GAME INITIALIZATION ----------------------

InitGame:
    call ClearScreen

    ; Initialize score and lives
    mov byte [score_thousands], 0
    mov byte [score_hundreds], 0
    mov byte [score_tens], 0
    mov byte [score_ones], 0

    mov byte [lives], INITIAL_LIVES

    ; Initialize bricks array to 1 and bricks_left = BRICK_ROWS*BRICK_COLS
    mov cx, BRICK_ROWS*BRICK_COLS
    mov si, bricks
InitBricksLoop:
    mov byte [si], 1
    inc si
    loop InitBricksLoop

    mov ax, BRICK_ROWS*BRICK_COLS
    mov [bricks_left], ax

    ; Initialize paddle
    mov byte [paddle_row], PADDLE_ROW
    mov byte [paddle_x], 40 - PADDLE_WIDTH/2

    ; Initialize ball (just above paddle, in the middle)
    mov al, [paddle_row]
    dec al
    mov [ball_y], al

    mov al, [paddle_x]
    add al, PADDLE_WIDTH/2
    mov [ball_x], al

    mov byte [ball_dx], 1           ; start moving right/up
    mov byte [ball_dy], 0FFh        ; -1

    call DrawScoreboard
    call DrawBricks
    call DrawPaddle
    call DrawBall
    ret

; DrawBricks:
DrawBricks:
    mov bl, COLOR_BRICK
    mov di, 0                      ; brick index
    mov ch, BRICK_ROWS            ; outer row counter
    mov bh, 0                      ; row index 0..BRICK_ROWS-1
BrickRowLoop:
    mov cl, BRICK_COLS            ; col counter
    mov al, BRICKS_TOP_ROW
    add al, bh                    ; screen row
    mov [tmp_row], al

    mov dl, BRICKS_LEFT_COL       ; start column
BrickColLoop:
    ; check brick array
    mov si, bricks
    add si, di
    mov al, [si]
    cmp al, 0
    je SkipBrickDraw

    mov dh, [tmp_row]
    mov al, BRICK_CHAR
    ; draw BRICK_WIDTH characters to make it look wider
    push cx
    push dx
    push di

    mov cx, BRICK_WIDTH
    mov ah, 0
BrickWidthLoop:
        ; draw brick cell
        mov dh, [tmp_row]
        mov bl, COLOR_BRICK
        call DrawChar
        inc dl
        loop BrickWidthLoop

    pop di
    pop dx
    pop cx

SkipBrickDraw:
    inc di
    mov al, BRICK_WIDTH
    add dl, al

    dec cl
    jnz BrickColLoop

    inc bh
    dec ch
    jnz BrickRowLoop

    ret

; DrawPaddle:
DrawPaddle:
    mov dh, [paddle_row]
    mov dl, [paddle_x]
    mov bl, COLOR_PADDLE
    mov al, PADDLE_CHAR
    mov cx, PADDLE_WIDTH
DrawPaddleLoop:
    call DrawChar
    inc dl
    loop DrawPaddleLoop
    ret

; ClearPaddle:
ClearPaddle:
    mov dh, [paddle_row]
    mov dl, [paddle_x]
    mov bl, COLOR_TEXT
    mov al, ' '
    mov cx, PADDLE_WIDTH
ClearPaddleLoop:
    call DrawChar
    inc dl
    loop ClearPaddleLoop
    ret

; DrawBall:
DrawBall:
    mov dh, [ball_y]
    mov dl, [ball_x]
    mov bl, COLOR_BALL
    mov al, BALL_CHAR
    call DrawChar
    ret

; ClearBall:
ClearBall:
    mov dh, [ball_y]
    mov dl, [ball_x]
    mov bl, COLOR_TEXT
    mov al, ' '
    call DrawChar
    ret

; ------------------ INPUT HANDLING ---------------------------

; HandleInput:
;   Reads keyboard (non-blocking) and moves paddle or exits
HandleInput:
    mov ah, 01h
    int 16h
    jz HI_Done          ; no key

    mov ah, 00h
    int 16h             ; read key

    cmp al, 1Bh         ; ESC
    je ExitProgram

    ; arrow keys: AL = 0, AH = scan code
    cmp al, 0
    jne HI_Done

    cmp ah, 4Bh         ; Left arrow
    je MovePaddleLeft
    cmp ah, 4Dh         ; Right arrow
    je MovePaddleRight

HI_Done:
    ret

MovePaddleLeft:
    ; cannot go past column 0
    cmp byte [paddle_x], 0
    jbe HI_Done

    call ClearPaddle
    dec byte [paddle_x]
    call DrawPaddle
    ret

MovePaddleRight:
    ; cannot go beyond column 79
    mov al, [paddle_x]
    add al, PADDLE_WIDTH
    cmp al, 80
    jge HI_Done

    call ClearPaddle
    inc byte [paddle_x]
    call DrawPaddle
    ret

; ------------------ BALL PHYSICS & COLLISIONS ----------------

; GameLoop:
GameLoop:
MainLoop:
    call HandleInput
    call UpdateBall
    call SimpleDelay

    ; Check if lives == 0
    cmp byte [lives], 0
    je DoGameOver

    ; Check if all bricks cleared
    mov ax, [bricks_left]
    cmp ax, 0
    je DoWin

    jmp MainLoop

DoGameOver:
    call GameOverScreen
    ret

DoWin:
    call WinScreen
    ret

; UpdateBall:
UpdateBall:
    ; Compute new position (new_x, new_y)
    mov al, [ball_y]
    mov ah, [ball_dy]
    add al, ah
    mov [new_y], al

    mov al, [ball_x]
    mov ah, [ball_dx]
    add al, ah
    mov [new_x], al

    ; Walls: left/right
    mov al, [new_x]
    cmp al, 0
    jge UB_CheckRight
    mov byte [new_x], 0
    call ReverseDX

UB_CheckRight:
    mov al, [new_x]
    cmp al, 79
    jle UB_CheckTop
    mov byte [new_x], 79
    call ReverseDX

; Top wall (row 1 is the top; row 0 for score)
UB_CheckTop:
    mov al, [new_y]
    cmp al, 1
    jge UB_AfterTop
    mov byte [new_y], 1
    call ReverseDY

UB_AfterTop:

    ; Brick collision if moving up (ball_dy < 0)
    mov al, [ball_dy]
    cmp al, 0
    jge UB_SkipBricks
    call CheckBrickCollision
UB_SkipBricks:

    ; Paddle collision if moving down (ball_dy > 0)
    mov al, [ball_dy]
    cmp al, 0
    jle UB_SkipPaddle
    call CheckPaddleCollision
UB_SkipPaddle:

    ; Check if ball fell below paddle
    mov al, [new_y]
    cmp al, [paddle_row]
    jbe UB_NoLifeLoss

    ; lost life
    call LoseLife
    ret

UB_NoLifeLoss:
    ; Update ball on screen
    call ClearBall

    mov al, [new_y]
    mov [ball_y], al
    mov al, [new_x]
    mov [ball_x], al

    call DrawBall
    ret

ReverseDX:
    mov al, [ball_dx]
    neg al
    mov [ball_dx], al
    ret

ReverseDY:
    mov al, [ball_dy]
    neg al
    mov [ball_dy], al
    ret

; CheckPaddleCollision:
;   If new position is just above paddle and within paddle X-range,
;   change ball direction based on hit region.
CheckPaddleCollision:
    ; new_y must be paddle_row - 1
    mov al, [new_y]
    mov ah, [paddle_row]
    dec ah
    cmp al, ah
    jne CPC_Done

    ; Check if within paddle X range
    mov al, [new_x]
    mov ah, [paddle_x]
    cmp al, ah
    jb  CPC_Done

    mov ah, [paddle_x]
    add ah, PADDLE_WIDTH
    cmp al, ah
    jae CPC_Done

    ; It's a hit! Adjust directions.
    ; Compute hit position relative to paddle (0..PADDLE_WIDTH-1)
    mov bl, [paddle_x]
    sub al, bl         ; AL = hit index

    ; define 3 regions
    mov bl, PADDLE_WIDTH/3
    mov bh, bl
    shl bh, 1          ; BH = 2 * (PADDLE_WIDTH/3)

    cmp al, bl
    jb  HitLeft
    cmp al, bh
    jb  HitCenter
    jmp HitRight

HitLeft:
    mov byte [ball_dx], 0FFh      ; -1
    mov byte [ball_dy], 0FFh      ; -1
    jmp PaddleHitDone

HitCenter:
    mov byte [ball_dx], 0
    mov byte [ball_dy], 0FFh      ; -1
    jmp PaddleHitDone

HitRight:
    mov byte [ball_dx], 1
    mov byte [ball_dy], 0FFh      ; -1

PaddleHitDone:
    call Beep
CPC_Done:
    ret

; LoseLife:
LoseLife:
    call Beep
    call Beep

    dec byte [lives]
    call DrawScoreboard

    cmp byte [lives], 0
    jle LL_Done

    ; Reset ball and paddle for next life
    call ClearBall
    call ClearPaddle

    mov byte [paddle_x], 40 - PADDLE_WIDTH/2
    mov byte [paddle_row], PADDLE_ROW

    mov al, [paddle_row]
    dec al
    mov [ball_y], al

    mov al, [paddle_x]
    add al, PADDLE_WIDTH/2
    mov [ball_x], al

    mov byte [ball_dx], 1
    mov byte [ball_dy], 0FFh      ; -1

    call DrawPaddle
    call DrawBall

LL_Done:
    ret
; CheckBrickCollision:
;   Uses new_x,new_y. If ball is in bricks region, computes brick index,
;   checks if brick exists, clears it, updates score, reverses DY.
CheckBrickCollision:
    ; ---- Row range + row_index ----
    mov al, [new_y]
    sub al, BRICKS_TOP_ROW            ; al = new_y - BRICKS_TOP_ROW
    cmp al, BRICK_ROWS                ; if >= BRICK_ROWS, outside rows
    jae CBC_Done
    mov [tmp_row_index], al           ; 0 .. BRICK_ROWS-1

    ; ---- Column range + col_offset ----
    mov al, [new_x]
    sub al, BRICKS_LEFT_COL           ; al = new_x - BRICKS_LEFT_COL
    cmp al, BRICK_COLS*BRICK_WIDTH    ; if >= total brick width, outside
    jae CBC_Done
    mov [tmp_col_offset], al          ; 0 .. (BRICK_COLS*BRICK_WIDTH-1)

    ; ---- Compute col_index = col_offset / BRICK_WIDTH ----
    xor ah, ah
    mov bl, BRICK_WIDTH
    div bl                             ; AL = col_index, AH = remainder
    mov [tmp_col_index], al            ; 0 .. BRICK_COLS-1

    ; ---- index = row_index * BRICK_COLS + col_index ----
    mov al, [tmp_row_index]
    xor ah, ah
    mov bl, BRICK_COLS
    mul bl                             ; AX = row_index * BRICK_COLS
    mov bl, [tmp_col_index]
    xor bh, bh
    add ax, bx                         ; AX = index
    mov si, bricks
    add si, ax

    mov al, [si]
    cmp al, 0
    je CBC_Done                        ; no brick here

    ; ---- Hit a brick: remove it ----
    mov byte [si], 0

    ; decrement bricks_left
    mov ax, [bricks_left]
    dec ax
    mov [bricks_left], ax

    ; ---- Erase brick visually (fill width with spaces) ----
    ; screen_row = BRICKS_TOP_ROW + row_index
    mov al, [tmp_row_index]
    add al, BRICKS_TOP_ROW
    mov [tmp_row], al

    ; screen_col = BRICKS_LEFT_COL + col_index * BRICK_WIDTH
    mov al, [tmp_col_index]
    xor ah, ah
    mov bl, BRICK_WIDTH
    mul bl                             ; AX = col_index * BRICK_WIDTH
    add ax, BRICKS_LEFT_COL
    mov [tmp_col], al

    mov dh, [tmp_row]
    mov dl, [tmp_col]
    mov bl, COLOR_TEXT
    mov al, ' '
    mov cx, BRICK_WIDTH
CBC_EraseLoop:
    call DrawChar
    inc dl
    loop CBC_EraseLoop

    ; update score, bounce and beep
    call UpdateScoreOnBrickHit
    call DrawScoreboard
    call ReverseDY
    call Beep

CBC_Done:
    ret
; ------------------ DATA SECTION -----------------------------

; Messages (DOS '$'-terminated strings)
msgTitle       db "*** TEXT BREAKOUT GAME ***", "$"
msgRules1      db "Hit all the bricks with the ball to win.", "$"
msgRules2      db "You have 3 lives. Don't let the ball pass the paddle.", "$"
msgRules3      db "Ball moves at 45 or 90 degrees. Bricks give you points.", "$"
msgControls    db "Controls: LEFT/RIGHT arrows move paddle, ESC quits.", "$"
msgStart       db "Press ENTER to start, ESC to exit.", "$"
msgWin         db "YOU WIN! Congratulations!", "$"
msgGameOver    db "GAME OVER!", "$"
msgFinalScore  db "Final Score: ", "$"
msgPressAny    db "Press any key to exit...", "$"

; Score digits
score_thousands db 0
score_hundreds  db 0
score_tens      db 0
score_ones      db 0

lives           db INITIAL_LIVES

; Brick data
bricks_left     dw 0
bricks          times BRICK_TOTAL db 0

; Paddle
paddle_row      db 0
paddle_x        db 0

; Ball
ball_x          db 0
ball_y          db 0
ball_dx         db 0   ; -1,0,1
ball_dy         db 0   ; -1 or 1

; Temps
new_x           db 0
new_y           db 0
tmp_row         db 0
tmp_col         db 0
tmp_row_index   db 0
tmp_col_index   db 0
tmp_col_offset  db 0

; ------------------ END OF FILE ------------------------------
