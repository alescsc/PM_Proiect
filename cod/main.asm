; Proiect PM - microsistem cu 8086
; Fizadean Alexandru, UPT AC, anul 3

.model small
.stack 100h

; adrese 8251
USART_DATA  equ 05D0h   ; date
USART_CTRL  equ 05D2h   ; comanda / stare

; adrese 8255
PPI_PA      equ 0A50h   ; port A, date spre DB25
PPI_PB      equ 0A52h   ; port B, BUSY si ACK
PPI_PC      equ 0A54h   ; port C, tastatura si STROBE
PPI_CTRL    equ 0A56h   ; registrul de comanda

; porturile suplimentare (74LS273)
PORT0       equ 0800h   ; LED-uri 1-8
PORT1       equ 0802h   ; LED-uri 9-14
PORT2       equ 0804h   ; segmente / date LCD
PORT3       equ 0806h   ; ranguri afisaj, RS si E pentru LCD

.data
tasta_veche db 0          ; ultima tasta citita (0 = nimic)
ultima      db '0'        ; ultima cifra apasata
led_curent  db 0          ; LED-ul aprins acum (0 = niciunul)

led_umbra db 0FFh, 0FFh   ; copie port 0800H si 0802H (toate stinse)

; coduri 7 segmente, 0-F (aprins = 1, a = bit 0 ... g = bit 6)
tab_7seg db 3Fh, 06h, 5Bh, 4Fh, 66h, 6Dh, 7Dh, 07h
         db 7Fh, 6Fh, 77h, 7Ch, 39h, 5Eh, 79h, 71h

; masti coloane pentru PC (STROBE ramane 1)
col_masca db 0E0h, 0D0h, 0B0h

; taste: index = rand*3 + coloana
tab_taste db '1','2','3'
          db '4','5','6'
          db '7','8','9'
          db '*','0','#'

.code
; program principal: initializeaza DS, 8251 si 8255, apoi scaneaza tastatura in bucla
; o tasta noua se retine, se asteapta putin (anti-sarituri) si se proceseaza
; cat timp e tinuta apasata nu se mai proceseaza; la eliberare se sterge tasta_veche
start:
    mov ax, @data
    mov ds, ax

    call init_8251
    call init_8255

bucla:
    call scan_tastatura
    or al, al
    jz liber
    cmp al, tasta_veche
    je bucla             ; aceeasi tasta, inca apasata
    mov tasta_veche, al
    call intarziere      ; anti-sarituri
    call proceseaza_tasta
    jmp bucla

liber:
    cmp tasta_veche, 0
    je bucla             ; nimic de facut
    call intarziere      ; anti-sarituri la eliberare
    mov tasta_veche, 0
    jmp bucla

; programeaza 8251: 3 x 00h, reset 40h, mod 4Eh (async, x16, 8 biti, fara paritate,
; 1 stop), comanda 37h (TxEN, RxE, DTR, RTS, ER); viteza ~9766 baud din BAUD_CLK
; intrari: - | iesiri: - | pastreaza AX, CX, DX
init_8251 proc
    push ax
    push cx
    push dx

    mov dx, USART_CTRL
    xor al, al
    mov cx, 3
reset_00:
    out dx, al           ; 3 x 00h
    nop
    nop
    loop reset_00
    mov al, 40h          ; reset intern
    out dx, al
    nop
    nop

    mov al, 4Eh          ; async, x16, 8 biti, fara paritate, 1 stop
    out dx, al
    nop
    nop
    mov al, 37h          ; TxEN, RxE, DTR, RTS, ER
    out dx, al

    pop dx
    pop cx
    pop ax
    ret
init_8251 endp

; programeaza 8255: control 83h (PA out, PB in, PC sus out, PC jos in), PC = F0h (repaus),
; apoi stinge LED-urile (FFh) si pune pe 0 segmentele, rangurile, RS si E
; intrari: - | iesiri: - | modifica AL, DX
init_8255 proc
    mov dx, PPI_CTRL
    mov al, 83h          ; mod 0, PA out, PB in, PC sus out, PC jos in
    out dx, al

    mov dx, PPI_PC
    mov al, 0F0h         ; STROBE si coloane pe 1 (repaus)
    out dx, al

    mov dx, PORT0        ; LED-uri 1-8 stinse
    mov al, 0FFh
    out dx, al
    mov dx, PORT1        ; LED-uri 9-14 stinse
    out dx, al
    xor al, al
    mov dx, PORT2        ; segmente stinse
    out dx, al
    mov dx, PORT3        ; ranguri stinse, RS = 0, E = 0
    out dx, al
    ret
init_8255 endp

; trimite caracterul din AL pe serial: asteapta TxRDY (bit 0 din stare),
; apoi il scrie la 05D0H; fara 8251 ramane in bucla de asteptare
; intrari: AL = caracter | iesiri: - | pastreaza AX, DX
tx_serial proc
    push ax
    push dx
    mov ah, al           ; pastrez caracterul
    mov dx, USART_CTRL
tx_asteapta:
    in al, dx
    test al, 01h         ; TxRDY?
    jz tx_asteapta
    mov dx, USART_DATA
    mov al, ah
    out dx, al
    pop dx
    pop ax
    ret
tx_serial endp

; primeste un caracter de pe serial: asteapta RxRDY (bit 1 din stare),
; apoi il citeste de la 05D0H
; intrari: - | iesiri: AL = caracter | pastreaza DX
rx_serial proc
    push dx
    mov dx, USART_CTRL
rx_asteapta:
    in al, dx
    test al, 02h         ; RxRDY?
    jz rx_asteapta
    mov dx, USART_DATA
    in al, dx
    pop dx
    ret
rx_serial endp

; trimite caracterul din AL pe paralel: asteapta BUSY = 0, pune datele pe PA,
; da impuls STROBE (PC7 = 0, apoi 1) si asteapta ACK sa coboare si sa revina
; intrari: AL = caracter | iesiri: - | pastreaza AX, DX
tx_paralel proc
    push ax
    push dx

    mov ah, al           ; pastrez caracterul
tp_busy:
    mov dx, PPI_PB
    in al, dx
    test al, 01h         ; BUSY?
    jnz tp_busy          ; BUSY = 1 -> astept

    mov dx, PPI_PA
    mov al, ah
    out dx, al           ; datele pe DB25

    mov dx, PPI_PC
    mov al, 70h          ; STROBE = 0
    out dx, al
    nop
    nop
    nop
    nop
    mov al, 0F0h         ; STROBE = 1
    out dx, al

    mov dx, PPI_PB
tp_ack0:
    in al, dx
    test al, 02h         ; ACK?
    jnz tp_ack0          ; astept ACK = 0
tp_ack1:
    in al, dx
    test al, 02h
    jz tp_ack1           ; astept ACK = 1 la loc

    pop dx
    pop ax
    ret
tx_paralel endp

; coboara pe rand cate o coloana (PC4-PC6) si citeste randurile (PC0-PC3);
; un rand pe 0 = tasta apasata; caracterul se ia din tab_taste la indexul
; rand * 3 + coloana; la final PC = F0h
; intrari: - | iesiri: AL = caracter ASCII, sau 0 daca nu e nicio tasta
; pastreaza BX, CX, DX, SI
scan_tastatura proc
    push bx
    push cx
    push dx
    push si

    xor si, si           ; coloana 0
scan_col:
    mov dx, PPI_PC
    mov al, col_masca[si]
    out dx, al           ; coboara coloana curenta
    in al, dx            ; citeste randurile
    and al, 0Fh
    cmp al, 0Fh
    jne scan_gasit       ; un rand e pe 0
    inc si
    cmp si, 3
    jb scan_col
    xor al, al           ; nimic apasat
    jmp scan_iesire

scan_gasit:
    xor bx, bx           ; BX = nr rand
scan_rand:
    shr al, 1
    jnc scan_cod         ; bitul era 0 -> rand gasit
    inc bx
    jmp scan_rand
scan_cod:
    mov cx, bx
    shl bx, 1
    add bx, cx           ; BX = rand * 3
    add bx, si           ; + coloana
    mov al, tab_taste[bx]

scan_iesire:
    mov cl, al           ; pastrez rezultatul
    mov dx, PPI_PC
    mov al, 0F0h         ; repaus: coloane si STROBE pe 1
    out dx, al
    mov al, cl

    pop si
    pop dx
    pop cx
    pop bx
    ret
scan_tastatura endp

; aprinde/stinge un LED: LED 1-8 pe PORT0, LED 9-14 pe PORT1
; 74LS273 nu se poate citi, deci starea celorlalte LED-uri e tinuta in led_umbra
; intrari: AL = LED (1-14), AH = 1 aprinde / 0 stinge | iesiri: -
; pastreaza toate registrele
led_onoff proc
    push ax
    push bx
    push cx
    push dx
    push si

    mov cl, al
    dec cl               ; LED 1-14 -> bit 0-13
    xor si, si           ; SI = 0 -> primul port
    mov dx, PORT0
    cmp cl, 8
    jb led_masca
    sub cl, 8            ; LED 9-14 -> bit 0-5
    inc si               ; SI = 1 -> al doilea port
    mov dx, PORT1
led_masca:
    mov bl, 1
    shl bl, cl           ; masca bitului
    mov al, led_umbra[si]
    cmp ah, 0
    je led_stinge
    not bl
    and al, bl           ; aprins = bit 0
    jmp led_scrie
led_stinge:
    or al, bl            ; stins = bit 1
led_scrie:
    mov led_umbra[si], al
    out dx, al

    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
led_onoff endp

; afiseaza o cifra hexa pe un rang cu 7 segmente: ia codul din tab_7seg (XLAT),
; stinge rangurile, scrie segmentele la PORT2 si aprinde rangul la PORT3
; intrari: AL = cifra (0-15), AH = rang (0-5, DS1 = 0) | iesiri: -
; pastreaza AX, BX, CX, DX
afis_hexa proc
    push ax
    push bx
    push cx
    push dx

    mov cl, ah           ; rangul in CL
    and al, 0Fh          ; doar 0-15
    mov bx, offset tab_7seg
    xlat                 ; AL = cod segmente
    mov ch, al           ; il tin in CH

    mov dx, PORT3
    xor al, al
    out dx, al           ; stinge toate rangurile

    mov dx, PORT2
    mov al, ch
    out dx, al           ; segmentele cifrei

    mov al, 1
    shl al, cl           ; bitul rangului
    mov dx, PORT3
    out dx, al           ; aprinde rangul

    pop dx
    pop cx
    pop bx
    pop ax
    ret
afis_hexa endp

; pauza scurta (~14 ms) pentru anti-sarituri
; intrari: - | iesiri: - | pastreaza CX
intarziere proc
    push cx
    mov cx, 4000
int_bucla:
    loop int_bucla
    pop cx
    ret
intarziere endp

; stinge LED-ul aprins acum (led_curent), daca exista
; intrari: - | iesiri: - | pastreaza AX
stinge_curent proc
    push ax
    mov al, led_curent
    or al, al
    jz sc_gata
    mov ah, 0
    call led_onoff
    mov led_curent, 0
sc_gata:
    pop ax
    ret
stinge_curent endp

; cifra: o retine in ultima, o afiseaza pe DS1, aprinde LED-ul ei (0 -> LED 10)
; si o trimite pe serial; *: trimite pe paralel ultima cifra apasata;
; #: stinge LED-ul aprins
; intrari: AL = tasta (ASCII) | iesiri: - | pastreaza AX, BX
proceseaza_tasta proc
    push ax
    push bx

    mov bl, al
    cmp bl, '*'
    je pt_paralel
    cmp bl, '#'
    je pt_stinge

    mov ultima, bl       ; cifra: o tin minte
    mov al, bl
    sub al, '0'          ; ASCII -> valoare
    mov ah, 0            ; rang 0 = DS1
    call afis_hexa

    call stinge_curent
    mov al, bl
    sub al, '0'
    jnz pt_led
    mov al, 10           ; cifra 0 -> LED 10
pt_led:
    mov led_curent, al
    mov ah, 1
    call led_onoff

    mov al, bl
    call tx_serial       ; ultimul, poate bloca fara hardware
    jmp pt_gata

pt_paralel:
    mov al, ultima
    call tx_paralel
    jmp pt_gata

pt_stinge:
    call stinge_curent

pt_gata:
    pop bx
    pop ax
    ret
proceseaza_tasta endp

end start