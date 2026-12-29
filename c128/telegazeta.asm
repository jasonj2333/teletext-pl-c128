; Telegazeta C128 - przegladarka polskiej telegazety (VDC 64 KB + WiC64 albo Ultimate II+)
; Skladnia 64tass, plik w UTF-8 (opcja -a). Budowanie: php c128/buduj.php
; Z opcja -D TEENSY=1 powstaje osobna wersja dla karty TeensyROM (zamiast WiC64 i Ultimate).
;
; Na podstawie projektow (licencja BSD 2-Clause, tekst w dane/LICENCJA-teletext-c128.txt):
; - teletext-c128, The8BitTheory (Martin Goodwell), 2025: czcionka 16x9, ustawienia VDC, uklad danych
;   https://github.com/The8BitTheory/teletext-c128
; - wic64-library, Copyright 2023 Henning Liebenau: protokol WiC64
;   https://github.com/WiC64-Team/wic64-library
; Obsluga Ultimate II+ napisana wg dokumentacji i zrodel 1541ultimate (Gideon Zweijtzer)
; i ultimateii-dos-lib (Scott Hutter, Francesco Sblendorio):
;   https://github.com/GideonZ/1541ultimate, https://github.com/xlar54/ultimateii-dos-lib
; Obsluga TeensyROM napisana wg dokumentacji i zrodel TeensyROM (Travis Smith, licencja MIT):
;   https://github.com/SensoriumEmbedded/TeensyROM

        .cpu "6502"

        .weak
TEENSY  = 0
        .endweak

; --- pamiec -------------------------------------------------------------
PAKIET  = $4000                 ; 6656 bajtow ze strona.php
P_NAGL  = PAKIET+960
P_ATR   = PAKIET+1024
P_ZEST  = PAKIET+2048
ROZMIAR = 6656
ZNVIC   = $3800                 ; zestaw znakow ekranu 40-kolumnowego
TAB_STR = $60                   ; strona $6000: zestaw strony (18 stron po 256)
TAB_WL  = $72                   ; strona $7200: zestaw wlasny
EKRAN   = $8400                 ; ekran lokalny: znaki, a od +1024 atrybuty

; --- strona zerowa (obszar BASIC-a, ktory jest wylaczony) ---------------
zr      = $fa                   ; wskaznik zrodla
zn      = $fc                   ; wskaznik znakow
at      = $60                   ; wskaznik atrybutow
adr     = $62                   ; adres w pamieci VDC
licz    = $64                   ; liczniki czekania (3 bajty)
ile     = $67                   ; liczba bajtow do odebrania
cel     = $69                   ; wskaznik zapisu
wiersz  = $6b
bufor   = $6c                   ; bufor obrazu, po ktorym rysujemy (0/1)
tabl    = $6d                   ; strona tablicy znakow
linia   = $6e
tmp     = $6f

; --- KERNAL i uklady ----------------------------------------------------
SETBNK  = $ff68
SETMSG  = $ff90
READST  = $ffb7
SETLFS  = $ffba
SETNAM  = $ffbd
OPEN    = $ffc0
CLOSE   = $ffc3
CHKIN   = $ffc6
CLRCHN  = $ffcc
BASIN   = $ffcf
LOAD    = $ffd5
SAVE    = $ffd8
GETIN   = $ffe4
MMU     = $ff00
VDCA    = $d600
VDCD    = $d601
U_STAN  = $df1c                 ; Ultimate: stan (odczyt), sterowanie (zapis)
U_POLEC = $df1d                 ; bajty polecenia (zapis)
U_IDENT = $df1d                 ; znak rozpoznawczy (odczyt)
U_DANE  = $df1e
U_STATUS = $df1f
U_ZNAK  = $c9
T_DANE  = $de00                 ; TeensyROM jako modem Turbo232: odczyt i zapis bajtu
T_STAN  = $de01                 ; 6 = brak polaczenia, 4 = mozna wysylac, 3 = jest bajt
T_POLEC = $de02
T_STER  = $de03
T_TURBO = $de07                 ; 0 = 230400 bit/s

        .enc "pl"
        .cdef " ~", 32
        .cdef "ąą", 128
        .cdef "ćć", 129
        .cdef "ęę", 130
        .cdef "łł", 131
        .cdef "ńń", 132
        .cdef "óó", 133
        .cdef "śś", 134
        .cdef "źź", 135
        .cdef "żż", 136
        .cdef "ĄĄ", 137
        .cdef "ĆĆ", 138
        .cdef "ĘĘ", 139
        .cdef "ŁŁ", 140
        .cdef "ŃŃ", 141
        .cdef "ÓÓ", 142
        .cdef "ŚŚ", 143
        .cdef "ŹŹ", 144
        .cdef "ŻŻ", 145

; atrybuty: starsze 4 bity = znak, mlodsze = tlo
BIALY   = $f0
ZOLTY   = $d0
CYJAN   = $70
ZIELONY = $50
CZERW   = $90
SZARY   = $e0

        * = $1c01
        .word koniecb, 10
        .byte $9e
        .byte '0'+start/1000, '0'+(start/100)%10, '0'+(start/10)%10, '0'+start%10
        .byte 0
koniecb .word 0

; ========================================================================
start   lda #$0e                ; RAM do $bfff, KERNAL i I/O
        sta MMU
        cld
        lda $ba                 ; stacja, z ktorej wczytano program
        cmp #8
        bcs +
        lda #8
+       sta stacja
        lda #0
        sta $9d                 ; bez komunikatow KERNAL-a
        jsr SETMSG
        lda #<$ff33             ; RUN/STOP+RESTORE nic nie robi
        sta $0318
        lda #>$ff33
        sta $0319

        ldx #7                  ; F1-F8 jako pojedyncze kody zamiast polecen BASIC-a
-       lda #1
        sta $1000,x
        lda fkody,x
        sta $100a,x
        dex
        bpl -

        jsr szybko

        lda #<font              ; zestaw wlasny: 96 znakow ASCII i 18 polskich
        sta zr
        lda #>font
        sta zr+1
        lda #TAB_WL
        ldy #96+18
        jsr mktab

        jsr vdcinit
        jsr wczytaj_adres
        jsr vicinit
        jsr pomoc_ekran
        jsr pobierz

; --- glowna petla -------------------------------------------------------
petla   jsr wolno               ; na czas czekania widac ekran 40-kolumnowy
-       jsr GETIN
        beq -
        cmp #'0'
        bcc +
        cmp #'9'+1
        bcs +
        jsr cyfra
        jmp petla
+       cmp #$21                ; Shift + 1-9: kanal
        bcc +
        cmp #$2a
        bcs +
        ora #$10
        tax
        lda #0
        sta wpis
        jsr ustkanal
        jmp petla
+       ldx #0
-       ldy klawisze,x
        beq petla
        cmp klawisze,x
        beq +
        inx
        bne -
+       lda #0                  ; kazdy inny klawisz przerywa wpisywanie numeru
        sta wpis
        txa
        asl a
        tax
        lda akcje+1,x
        pha
        lda akcje,x
        pha
        jmp skok


skok    pla                     ; wywolanie akcji z powrotem do petli
        sta skokad+1
        pla
        sta skokad+2
skokad  jsr $ffff
        jmp petla

klawisze
        .byte $2b, $11          ; + oraz kursor w dol
        .byte $2d, $91          ; - oraz kursor w gore
        .byte $1d, $9d          ; kursor w prawo, w lewo
        .byte $13, $52, $0d     ; HOME, R, RETURN
        .byte $4b, $cb          ; K, Shift K
        .byte $85, $86, $87, $88 ; F1 F3 F5 F7
        .byte $89, $8a, $8b, $8c ; F2 F4 F6 F8
        .byte $48, $41, $58, $14 ; H, A, X, DEL
        .if TEENSY == 0
        .byte $55               ; U
        .endif
        .byte 0
akcje   .word podplus, podplus, podminus, podminus
        .word nastepna, poprzednia
        .word strona100, pobierz, pobierz
        .word nastkanal, poprzkanal
        .word przyc1, przyc2, przyc3, przyc4
        .word kanal1, kanal2, kanal3, kanal4
        .word pomoc, adres_edycja, wyjscie, pokaz_stan
        .if TEENSY == 0
        .word zmien_modul
        .endif
fkody   .byte $85, $89, $86, $8a, $87, $8b, $88, $8c

; --- akcje --------------------------------------------------------------
cyfra   ldx wpis
        bne +
        cmp #'1'                ; pierwsza cyfra: 1-8
        bcc cyfrak
        cmp #'9'
        bcs cyfrak
+       sta nowa,x
        inx
        stx wpis
        cpx #3
        bne pokaz_stan
        ldx #2
-       lda nowa,x
        sta strona,x
        dex
        bpl -
        lda #0
        sta wpis
od_pierwszej
        lda #1
        sta podstr
        sta podstron
        jmp pobierz
cyfrak  rts

pokaz_stan
        jsr stan
        jmp stan_widoczny

podplus ldx podstr
        inx
        cpx podstron
        bcc +
        beq +
        ldx #1
+       stx podstr
        jmp pobierz

podminus
        ldx podstr
        dex
        bne +
        ldx podstron
+       stx podstr
        jmp pobierz

strona100
        ldx #2
-       lda setka,x
        sta strona,x
        dex
        bpl -
        jmp od_pierwszej

nastepna
        ldy #11                 ; numer z naglowka, a gdy go brak: o jeden dalej
        jsr z_naglowka
        bcc od_pierwszej
        ldx #2
-       inc strona,x
        lda strona,x
        cmp #'9'+1
        bcc +
        lda #'0'
        sta strona,x
        dex
        bpl -
+       lda strona
        cmp #'9'
        bcs strona100
        jmp od_pierwszej

poprzednia
        ldy #8
        jsr z_naglowka
        bcc od_pierwszej
        ldx #2
-       dec strona,x
        lda strona,x
        cmp #'0'
        bcs +
        lda #'9'
        sta strona,x
        dex
        bpl -
+       lda strona
        cmp #'1'
        bcs +
        lda #'8'                ; przed 100 jest 899
        sta strona
+       jmp od_pierwszej

przyc1  ldy #14
        .byte $2c
przyc2  ldy #17
        .byte $2c
przyc3  ldy #20
        .byte $2c
przyc4  ldy #23
        jsr z_naglowka
        bcs +
        jmp od_pierwszej
+       rts

; Y = polozenie numeru w naglowku; C=0: przepisano do strona
z_naglowka
        lda mamstrone
        beq zn_brak
        lda P_NAGL,y
        cmp #'1'
        bcc zn_brak
        cmp #'9'
        bcs zn_brak
        ldx #0
-       lda P_NAGL,y
        sta strona,x
        iny
        inx
        cpx #3
        bne -
        clc
        rts
zn_brak sec
        rts

nastkanal
        ldx kanal
        inx
        cpx #'9'+1
        bcc ustkanal
kanal1  ldx #'1'
        .byte $2c
kanal2  ldx #'2'
        .byte $2c
kanal3  ldx #'3'
        .byte $2c
kanal4  ldx #'4'
ustkanal
        stx kanal
        jmp strona100

poprzkanal
        ldx kanal
        dex
        cpx #'1'
        bcs ustkanal
        ldx #'9'
        bne ustkanal

wyjscie lda #0                  ; reset przywraca zwykly ekran i zestaw znakow
        sta $d030
        sei
        sta MMU
        jmp ($fffc)

; --- pobranie i pokazanie strony ----------------------------------------
pobierz jsr szybko
        lda #<t_pobieram
        ldy #>t_pobieram
        ldx #CYJAN
        jsr komunikat
        jsr pokaz_stan
        jsr zloz_adres
        jsr siec
        bcs blad
        lda P_NAGL              ; czy to na pewno nasz pakiet?
        cmp #'T'
        bne zly
        lda P_NAGL+1
        cmp #'G'
        bne zly
        lda rozm
        cmp #<ROZMIAR
        bne zly
        lda rozm+1
        cmp #>ROZMIAR
        bne zly

        lda #1
        sta mamstrone
        lda P_NAGL+41
        sta podstron
        jsr bez_komunikatu
        ldx #4                  ; godzina pobrania
-       lda P_NAGL+42,x
        sta godzina,x
        dex
        bpl -
        lda #<P_ZEST
        sta zr
        lda #>P_ZEST
        sta zr+1
        lda #TAB_STR
        ldy #0                  ; 256 znakow
        jsr mktab
pokaz_strone
        jsr szybko
        lda #>PAKIET
        ldx #TAB_STR
        jmp rysuj

zly     lda #<t_zly
        ldy #>t_zly
        bne blad2
blad    tax
        lda bledyl,x
        ldy bledyh,x
blad2   ldx #0
        stx mamstrone
        ldx #CZERW
        jsr komunikat
        jmp pokaz_stan

bledyl  .byte <t_brakwic, <t_czas, <t_siec, <t_brakult, <t_tylkohttp
bledyh  .byte >t_brakwic, >t_czas, >t_siec, >t_brakult, >t_tylkohttp

; --- pasek stanu ---------------------------------------------------------
; A/Y = tekst zakonczony zerem, X = kolor
komunikat
        sta zr
        sty zr+1
        stx kolkom
        ldy #0
        ldx #0
-       lda (zr),y
        beq +
        sta tekkom,x
        iny
        inx
        cpx #17
        bne -
+       lda #' '
-       cpx #17
        bcs +
        sta tekkom,x
        inx
        bne -
+       rts

bez_komunikatu
        lda #<t_pusty
        ldy #>t_pusty
        ldx #BIALY
        jmp komunikat

; sklada pasek w pamieci
stan    ldx #39
-       lda #' '
        sta pasek,x
        lda #BIALY
        sta paseka,x
        dex
        bpl -
        lda kanal               ; nazwa kanalu, 8 znakow
        sec
        sbc #'1'
        asl a
        asl a
        asl a
        tay
        ldx #0
-       lda nazwy,y
        sta pasek,x
        iny
        inx
        cpx #8
        bne -
        ldx #0                  ; numer strony albo wpisywane cyfry
-       lda wpis
        beq stnum
        cpx wpis
        lda #'-'
        bcs +
        lda nowa,x
+       sta pasek+9,x
        lda #ZOLTY
        sta paseka+9,x
        bne stdal
stnum   lda strona,x
        sta pasek+9,x
stdal   inx
        cpx #3
        bne -
        ldy #13                 ; podstrona/liczba podstron
        lda podstr
        jsr liczba
        lda #'/'
        sta pasek,y
        iny
        lda podstron
        jsr liczba
        ldx #16
-       lda tekkom,x
        sta pasek+18,x
        lda kolkom
        sta paseka+18,x
        dex
        bpl -
        ldx #4
-       lda godzina,x
        sta pasek+35,x
        dex
        bpl -
        rts

; A = 0-99, zapis do paska od pozycji Y
liczba  ldx #'0'
-       cmp #10
        bcc +
        sbc #10
        inx
        bne -
+       pha
        cpx #'0'
        beq +
        txa
        sta pasek,y
        iny
+       pla
        ora #'0'
        sta pasek,y
        iny
        rts

stan_widoczny
        lda widoczny
        sta bufor
stan_rys
        lda #<pasek
        sta zn
        lda #>pasek
        sta zn+1
        lda #<paseka
        sta at
        lda #>paseka
        sta at+1
        lda #0
        sta wiersz
        lda #TAB_WL
        sta tabl
        jmp rwiersz

; --- rysowanie -----------------------------------------------------------
; A = strona pamieci z danymi (znaki, +4 strony atrybuty), X = tablica znakow
; Rysuje po niewidocznym buforze i dopiero wtedy go pokazuje.
rysuj   sta zn+1
        clc
        adc #4
        sta at+1
        stx tabl
        lda #0
        sta zn
        sta at
        lda widoczny
        eor #1
        sta bufor
        lda #1
        sta wiersz
-       jsr rwiersz
        lda zn
        clc
        adc #40
        sta zn
        bcc +
        inc zn+1
+       lda at
        clc
        adc #40
        sta at
        bcc +
        inc at+1
+       inc wiersz
        lda wiersz
        cmp #25
        bne -
        jsr stan
        jsr stan_rys
        lda bufor
        sta widoczny
; pokazanie bufora "widoczny"
przelacz
        ldy #0                  ; czekamy na wygaszanie, zeby obraz nie mignal
        ldx #0
-       lda VDCA
        and #$20
        bne +
        dex
        bne -
        dey
        bne -
+       ldy widoczny
        lda obrazh,y
        ldx #12
        jsr vput
        lda obrazl,y
        ldx #13
        jsr vput
        lda atryh,y
        ldx #20
        jsr vput
        lda atryl,y
        ldx #21
        jmp vput

obrazl  .byte <0, <20000
obrazh  .byte >0, >20000
atryl   .byte <18000, <38000
atryh   .byte >18000, >38000

; jeden wiersz: 40 znakow z (zn), 40 atrybutow z (at)
rwiersz ldy bufor
        lda obrazl,y
        sta adr
        lda obrazh,y
        sta adr+1
        ldx wiersz
        beq rw1
-       lda adr
        clc
        adc #<720
        sta adr
        lda adr+1
        adc #>720
        sta adr+1
        dex
        bne -
rw1     jsr vadres
        lda tabl
        sta rwl+2
        sta rwp+2
        inc rwp+2
        lda #9
        sta linia
rwlin   ldy #0
rwzn    lda (zn),y
        tax
-       bit VDCA
        bpl -
rwl     lda $ff00,x
        sta VDCD
-       bit VDCA
        bpl -
rwp     lda $ff00,x
        sta VDCD
        iny
        cpy #40
        bne rwzn
        inc rwl+2
        inc rwl+2
        inc rwp+2
        inc rwp+2
        dec linia
        bne rwlin

        ldy bufor               ; atrybuty: kazdy znak ma dwie kolumny
        lda atryl,y
        sta adr
        lda atryh,y
        sta adr+1
        ldx wiersz
        beq rw2
-       lda adr
        clc
        adc #80
        sta adr
        bcc +
        inc adr+1
+       dex
        bne -
rw2     jsr vadres
        ldy #0
rwat    lda (at),y
-       bit VDCA
        bpl -
        sta VDCD
-       bit VDCA
        bpl -
        sta VDCD
        iny
        cpy #40
        bne rwat
        rts

; ustawia adres zapisu i zostawia wybrany rejestr danych
vadres  lda adr+1
        ldx #18
        jsr vput
        lda adr
        ldx #19
        jsr vput
        lda #31
        sta VDCA
        rts

vput    stx VDCA
-       bit VDCA
        bpl -
        sta VDCD
        rts

vget    stx VDCA
-       bit VDCA
        bpl -
        lda VDCD
        rts

; Zestaw znakow -> 18 tablic po 256 bajtow (bajt nr j kazdego znaku w tablicy j).
; zr = dane od kodu 32, A = pierwsza strona tablic, Y = liczba znakow (0 = 256)
mktab   sta tabl
        sty tmp
        ldx #32
mkzn    lda tabl
        sta mkst+2
        ldy #0
-       lda (zr),y
mkst    sta $ff00,x
        inc mkst+2
        iny
        cpy #18
        bne -
        lda zr
        clc
        adc #18
        sta zr
        bcc +
        inc zr+1
+       inx
        dec tmp
        bne mkzn
        rts

; --- tryb VDC: bitmapa 640x225, 64 KB, atrybuty co 9 linii ----------------
vdcinit ldx #28                 ; adresowanie 64 KB
        jsr vget
        ora #$10
        jsr vput
        lda #<18000             ; czarne atrybuty, zeby nie bylo widac smieci
        sta adr
        lda #>18000
        sta adr+1
        jsr vadres
        ldy #8
        ldx #0
-       bit VDCA
        bpl -
        lda #0
        sta VDCD
        inx
        bne -
        dey
        bne -
        lda #0
        sta widoczny
        jsr przelacz
        ldx #10                 ; bez kursora
        lda #$20
        jsr vput
        ldx #4                  ; PAL: 39, NTSC: 32
        jsr vget
        cmp #36
        lda #35
        ldy #5
        bcs +
        lda #29
        ldy #3
+       jsr vput
        ldx #5
        tya
        jsr vput
        ldx #9
        lda #8
        jsr vput
        ldx #36
        lda #0
        jsr vput
        ldx #26
        lda #$f0
        jsr vput
        ldx #25
        jsr vget
        ora #$80
        jmp vput

; --- ekran 40-kolumnowy (VIC) ----------------------------------------------
; Przy 2 MHz VIC nie moze nic wyswietlac, wiec wlaczamy je tylko na czas pracy.
szybko  lda $d011
        and #$6f
        sta $d011
        lda #1
        sta $d030
        rts

wolno   lda #0
        sta $d030
        lda $d011
        and #$7f
        ora #$10
        sta $d011
        rts

vicinit sei                     ; kopia malych i wielkich liter z ROM-u znakow
        lda #$0f
        sta MMU
        lda #0
        sta zr
        sta cel
        lda #$d8
        sta zr+1
        lda #>ZNVIC
        sta cel+1
        ldy #0
        ldx #8
-       lda (zr),y
        sta (cel),y
        iny
        bne -
        inc zr+1
        inc cel+1
        dex
        bne -
        lda #$0e
        sta MMU
        cli
        lda #<(ZNVIC+97*8)      ; polskie litery: litera bazowa + nakladka
        sta cel
        lda #>(ZNVIC+97*8)
        sta cel+1
        lda #>ZNVIC
        sta zr+1
        lda #0
        sta tmp
vicpl   ldx tmp
        lda vicbaza,x
        sta zr
        txa
        asl a
        asl a
        asl a
        tax
        ldy #0
-       lda (zr),y
        ora vicnakl,x
        sta (cel),y
        inx
        iny
        cpy #8
        bne -
        lda cel
        clc
        adc #8
        sta cel
        inc tmp
        lda tmp
        cmp #9
        bne vicpl

        ldx #0
-       lda #32
        sta $0400,x
        sta $0500,x
        sta $0600,x
        sta $06e8,x
        inx
        bne -
        lda #0
        sta $d020
        sta $d021
        lda #$1e                ; ekran $0400, znaki $3800
        sta $0a2c               ; stad bierze to przerwanie KERNAL-a
        sta $d018
        lda #<e_vic
        ldy #>e_vic
        sta zr
        sty zr+1
        lda #>$0400
        sta ekp
        lda #>($d800-$0400)
        sta ekd
        jsr eknap
        jsr vicmodul

vicadres
        ldx #0                  ; adres konwertera, do 38 znakow
-       lda serwer,x
        beq +
        cmp #$60
        bcc vicad1
        sbc #$60                ; ASCII -> kody ekranowe malych liter
vicad1  sta $0400+21*40+1,x
        lda #5
        sta $d800+21*40+1,x
        inx
        cpx #38
        bne -
+       lda #32
-       cpx #38
        bcs +
        sta $0400+21*40+1,x
        inx
        bne -
+       rts

; --- WiC64 ---------------------------------------------------------------
; sklada zapytanie HTTP GET w "zapyt"
zloz_adres
        ldx #0
-       lda serwer,x
        beq +
        sta url,x
        inx
        bne -
+       ldy #0
-       lda sciezka,y
        beq +
        sta url,x
        inx
        iny
        bne -
+       lda kanal
        sta url,x
        inx
        lda #'&'
        jsr dopisz
        lda #'s'
        jsr dopisz
        lda #'='
        jsr dopisz
        ldy #0
-       lda strona,y
        jsr dopisz
        iny
        cpy #3
        bne -
        lda #'&'
        jsr dopisz
        lda #'p'
        jsr dopisz
        lda #'='
        jsr dopisz
        ldy #'0'
        lda podstr
-       cmp #10
        bcc +
        sbc #10
        iny
        bne -
+       pha
        tya
        jsr dopisz
        pla
        ora #'0'
        jsr dopisz
        stx zapyt+2             ; dlugosc adresu
        lda #0
        sta zapyt+3
        rts
dopisz  sta url,x
        inx
        rts

        .if TEENSY == 0
; Wysyla zapyt, odbiera do PAKIET (nadmiar pomija). C=0: ok, rozm = liczba bajtow.
; C=1: A = 0 brak WiC64, 1 przekroczony czas, 2 blad sieci
wic64   sei
        lda #0
        sta kodbl
        lda #3
        sta czas
        lda $dd0d
        lda $dd02
        ora #$04
        sta $dd02
        lda $dd00               ; PA2 wysoko: C128 nadaje
        ora #$04
        sta $dd00
        lda #$ff
        sta $dd03
        lda zapyt+2
        clc
        adc #4
        sta tmp
        ldy #0
-       lda zapyt,y
        sta $dd01
        jsr czekaj
        bcs blwic1
        lda #1
        sta kodbl
        iny
        cpy tmp
        bne -

        lda #0                  ; zmiana kierunku
        sta $dd03
        lda #24                 ; ok. 11 sekund na odpowiedz serwera
        sta czas
        lda $dd00
        and #$fb
        sta $dd00
        jsr czekaj
        bcs blwic
        lda $dd01
        ldx #0
-       jsr czekaj
        bcs blwic
        lda $dd01
        sta odpow,x
        inx
        cpx #3
        bne -

        lda odpow+1
        sta rozm
        sta ile
        lda odpow+2
        sta rozm+1
        sta ile+1
        lda #<PAKIET
        sta cel
        lda #>PAKIET
        sta cel+1
        ldy #0
        jmp wicbajt
blwic1  jmp blwic
wicbajt lda ile
        ora ile+1
        beq wicok
        lda #$10                ; najczestszy przypadek bez skoku do procedury
        bit $dd0d
        bne +
        jsr czekaj2
        bcs blwic
+       lda $dd01
        ldx cel+1
        cpx #>(PAKIET+ROZMIAR)
        bcs +                   ; nadmiar tylko odczytujemy
        sta (cel),y
        inc cel
        bne +
        inc cel+1
+       lda ile
        bne +
        dec ile+1
+       dec ile
        jmp wicbajt

wicok   jsr wickon
        lda odpow
        bne +
        clc
        rts
+       lda #2
        sec
        rts
blwic
        jsr wickon
        lda kodbl
        sec
        rts
wickon  lda #0
        sta $dd03
        lda $dd0d
        cli
        rts

; czeka na potwierdzenie z WiC64 (FLAG2); C=1: minal czas
czekaj  lda #$10
        bit $dd0d
        bne czok
czekaj2 lda czas
        sta licz+2
        lda #0
        sta licz
        sta licz+1
        lda #$10
-       bit $dd0d
        bne czok
        dec licz
        bne -
        dec licz+1
        bne -
        dec licz+2
        bne -
        sec
        rts
czok    clc
        rts

; --- wybor modulu sieciowego --------------------------------------------------
; C=0: strona w PAKIET, rozm = liczba bajtow; C=1: A = numer komunikatu (bledyl)
siec    lda modul
        bne siecu
        jsr wic64
        bcc siekon
        cmp #1                  ; A=0: nie ma WiC64, wiec probujemy Ultimate
        bcs siekon
        lda U_IDENT
        cmp #U_ZNAK
        bne siebrak
        lda #1
        sta modul
        jsr vicmodul
siecu   lda #0                  ; Ultimate obslugujemy przy 1 MHz
        sta $d030
        jsr ultimate
        php
        pha
        jsr szybko
        pla
        plp
siekon  rts
siebrak lda #0
        sec
        rts

; klawisz U: WiC64 <-> Ultimate
zmien_modul
        lda modul
        bne +
        lda U_IDENT
        cmp #U_ZNAK
        beq +
        lda #<t_brakult
        ldy #>t_brakult
        ldx #CZERW
        jsr komunikat
        jmp pokaz_stan
+       lda modul
        eor #1
        sta modul
        jsr vicmodul
        jmp pobierz

        .endif

; nazwa modulu na ekranie 40-kolumnowym
vicmodul
        ldx #0
        ldy modul
        beq +
        ldx #12
+       ldy #0
-       lda v_moduly,x
        sta $0400+22*40+8,y
        lda #5
        sta $d800+22*40+8,y
        inx
        iny
        cpy #12
        bne -
        rts

        .if TEENSY == 0
; --- Ultimate II+ (Command Interface) -------------------------------------------
; Pobiera url do PAKIET. C=1: A = 1 minal czas, 2 blad sieci, 3 brak karty, 4 nie http
ultimate
        lda U_IDENT
        cmp #U_ZNAK
        bne ubrak
        lda U_STAN              ; przerwij to, co zostalo po poprzednim programie
        and #$30
        beq +
        lda #4
        sta U_STAN
+       lda #8
        sta U_STAN
        lda #$35
        ldx #0
        jsr uczekaj
        bcc +
ubrak   lda #3
        sec
        rts
+       ldx zapyt+2
        lda #0
        sta url,x
        jsr urozbierz
        bcc +
        lda #4
        rts

+       ldx #3                  ; polaczenie TCP: port, nazwa serwera, 0
        ldy #7
        jsr upolec
        lda uport
        sta U_POLEC
        lda uport+1
        sta U_POLEC
        ldx #0
-       lda uhost,x
        sta U_POLEC
        beq +
        inx
        bne -
+       jsr uwykonaj
        bcs uczasm
        lda U_DANE
        sta ugniazdo
        jsr upotwierdz
        bcs usiec

        jsr uzapytaj
        bcs uzle
        jsr uodbierz
uzle    php
        pha
        jsr uzamknij
        pla
        plp
        rts
uczasm  lda #1
        rts
usiec   lda #2
        sec
        rts

; X = cel, Y = numer polecenia
upolec  stx U_POLEC
        sty U_POLEC
        rts

uzapytaj
        ldx #3                  ; zapis do gniazda
        ldy #$11
        jsr upolec
        lda ugniazdo
        sta U_POLEC
        ldx #0
        jsr uwyslij             ; GET
        ldy usciezka
-       lda url,y
        beq +
        sta U_POLEC
        iny
        bne -
+       jsr uwyslij             ; HTTP/1.0, Host:
        ldy #0
-       lda uhost,y
        beq +
        sta U_POLEC
        iny
        bne -
+       jsr uwyslij             ; koniec naglowkow
        jsr uwykonaj
        bcs uczasm
-       bit U_STAN
        bpl +
        lda U_DANE
        jmp -
+       jsr upotwierdz
        bcs usiec
        rts

uwyslij lda uteksty,x           ; kolejny fragment zapytania od X
        beq +
        sta U_POLEC
        inx
        bne uwyslij
+       inx
        rts

; czyta gniazdo: do pelnej strony, zamkniecia polaczenia albo ok. 13 s ciszy
uodbierz
        lda #0
        sta unagl
        lda #<PAKIET
        sta cel
        lda #>PAKIET
        sta cel+1
uodcisz jsr uzegar
        lda ut0
        sta utcisza
        lda ut0+1
        sta utcisza+1
uodcz   ldx #3                  ; odczyt z gniazda, do 512 bajtow
        ldy #$10
        jsr upolec
        lda ugniazdo
        sta U_POLEC
        lda #<512
        sta U_POLEC
        lda #>512
        sta U_POLEC
        jsr uwykonaj
        bcs uczas2
        lda U_DANE              ; dlugosc; $ffff = na razie nic
        sta tmp
        lda U_DANE
        cmp #$ff
        beq unic
        ora tmp
        beq unic
unag    lda unagl               ; naglowki HTTP koncza dwa konce wiersza z rzedu
        cmp #2
        beq utresc
        bit U_STAN
        bpl umam
        lda U_DANE
        cmp #13
        beq unag
        cmp #10
        beq +
        lda #0
        sta unagl
        beq unag
+       inc unagl
        bne unag
utresc  ldy #0
-       bit U_STAN
        bpl umam
        lda U_DANE
        sta (cel),y
        inc cel
        bne -
        inc cel+1
        jmp -
umam    jsr upotwierdz
        bcs usiec2
        lda cel+1
        cmp #>(PAKIET+ROZMIAR)
        bcc uodcisz
        bcs ukoniec
unic    jsr upotwierdz
        bcs usiec2
        lda ustat+1             ; 01 = serwer zamknal polaczenie
        cmp #'1'
        beq ukoniec
        lda utcisza
        sta ut0
        lda utcisza+1
        sta ut0+1
        jsr uminelo
        bcs uczas2
        jmp uodcz
uczas2  lda #1                  ; tu zawsze C=1
        rts
usiec2  lda #2
        rts
ukoniec lda cel
        sta rozm
        lda cel+1
        sec
        sbc #>PAKIET
        sta rozm+1
        clc
        rts

uzamknij
        ldx #3
        ldy #9
        jsr upolec
        lda ugniazdo
        sta U_POLEC
        jsr uwykonaj
        bcs ukonr
-       bit U_STAN
        bpl upotwierdz
        lda U_DANE
        jmp -

; czeka na stan karty: A = maska, X = wartosc; C=1: minal czas
uczekaj sta umaska
        stx uwart
        jsr uzegar
-       lda U_STAN
        and umaska
        cmp uwart
        beq +
        jsr uminelo
        bcc -
        lda #4                  ; przerwij polecenie
        sta U_STAN
        rts
+       clc
ukonr   rts

uwykonaj
        lda #1
        sta U_STAN
        lda U_STAN
        and #8
        beq +
        sta U_STAN              ; skasuj blad
        sec
        rts
+       lda #$20
        tax
        bne uczekaj

; odczytuje status do ustat (2 znaki) i potwierdza odbior; C=1: status bledu
upotwierdz
        ldx #0
-       bit U_STAN
        bvc +
        lda U_STATUS
        cpx #2
        bcs -
        sta ustat,x
        inx
        bne -
+       lda #2
        sta U_STAN
        lda #$32
        ldx #0
        jsr uczekaj
        bcs ukonr
        lda ustat
        cmp #'0'+1              ; C=1 dla 1x i wiekszych
        rts

uzegar  sei                     ; zegar KERNAL-a, 1/60 s
        lda $a2
        sta ut0
        lda $a1
        sta ut0+1
        cli
        rts
uminelo sei                     ; C=1: minelo co najmniej 3*256/60 s
        lda $a2
        sec
        sbc ut0
        lda $a1
        sbc ut0+1
        cli
        cmp #3
        rts

; rozklada url na uhost, uport i usciezka; C=1: to nie jest http://
urzle   sec
        rts
urozbierz
        ldx #6
-       lda url,x
        cmp u_http,x
        bne urzle
        dex
        bpl -
        lda #80
        sta uport
        lda #0
        sta uport+1
        ldx #7
        ldy #0
-       lda url,x
        beq urzle
        cmp #'/'
        beq urkon
        cmp #':'
        beq urport
        sta uhost,y
        inx
        iny
        bne -
urport  lda #0
        sta uport
urcyfra inx
        lda url,x
        beq urzle
        cmp #'/'
        beq urkon
        sec
        sbc #'0'
        bcc urzle
        cmp #10
        bcs urzle
        pha
        lda uport               ; uport = uport*10 + cyfra
        sta tmp
        lda uport+1
        sta utmp
        jsr urazy2
        jsr urazy2
        lda uport
        clc
        adc tmp
        sta uport
        lda uport+1
        adc utmp
        sta uport+1
        jsr urazy2
        pla
        clc
        adc uport
        sta uport
        bcc urcyfra
        inc uport+1
        bne urcyfra
urkon   lda #0
        sta uhost,y
        stx usciezka
        cpy #1                  ; pusta nazwa: C=0, wiec odwracamy C
        rol a
        eor #1
        lsr a
        rts
urazy2  asl uport
        rol uport+1
        rts

u_http  .text "http://"
uteksty .text "GET ", 0
        .text " HTTP/1.0", 13, 10, "Host: ", 0
        .text 13, 10, "Connection: close", 13, 10, 13, 10, 0

        .else
; --- TeensyROM (modem Turbo232 z poleceniami AT) --------------------------------
; Pobiera url do PAKIET. C=0: rozm = liczba bajtow; C=1: A = numer komunikatu (bledyl)
siec    lda #0                  ; karte obslugujemy przy 1 MHz
        sta $d030
        jsr tpobierz
        php
        pha
        bcc +
        lda #0                  ; po bledzie modem ustawiamy od nowa
        sta tgotowy
+       jsr szybko
        pla
        plp
        rts

tpobierz
        ldx #$1e                ; rejestr sterujacy musi pamietac obie wartosci
        stx T_STER
        cpx T_STER
        bne tbrak
        ldx #$10                ; 8 bitow, predkosc z T_TURBO
        stx T_STER
        cpx T_STER
        bne tbrak
        lda #0
        sta T_TURBO
        lda T_TURBO
        cmp #4
        beq +
tbrak   lda #0
        sec
        rts
+       lda #$0b                ; odbior bez przerwan NMI, RTS i DTR wlaczone
        sta T_POLEC
        ldx zapyt+2
        lda #0
        sta url,x
        jsr trozbierz
        bcc +
        lda #4                  ; tylko http://
        rts
+       bit T_STAN
        bvs +
        jsr trozlacz            ; zostalo stare polaczenie
+       lda #2
        jsr toproznij
        lda tgotowy
        bne +
        lda #30
        jsr toproznij
        ldx #ta_echo-tteksty
        jsr tpolecenie
        bcs tkon
        ldx #ta_siec-tteksty    ; siec musi dzialac przed tzwolnij
        jsr tpolecenie
        bcs tkon
        inc tgotowy
+       jsr tzwolnij
        bcs tczas
        ldx #ta_dzwon-tteksty
        jsr twyslij
        bcs tczas
        jsr tnazwa
        bcs tczas
        ldx #ta_cr-tteksty
        lda tport
        bne +
        ldx #ta_port80-tteksty  ; bez portu karta wybralaby 6400
+       jsr tpolecenie
        bcs tkon
        jsr tzegar              ; polaczenie potwierdza jeszcze bit 6
-       bit T_STAN
        bvc +
        jsr tminelo
        cmp #1
        bcc -
        bcs tczas
+       ldx #ta_get-tteksty
        jsr twyslij
        bcs tczas
        ldy tsciezka
-       lda url,y
        beq +
        jsr tnadaj
        bcs tczas
        iny
        bne -
+       ldx #ta_host-tteksty
        jsr twyslij
        bcs tczas
        jsr tnazwa
        bcs tczas
        ldx #ta_koniec-tteksty
        jsr twyslij
        bcs tczas
        jmp todbierz
tczas   lda #1
        sec
tkon    rts

; wysyla polecenie od X i czeka na wiersz konczacy odpowiedz: OK albo CONNECT.
; C=1: A = 1 cisza, 2 inny wynik
tpolecenie
        jsr twyslij
        bcs tczas
tpwiersz
        ldy #0
-       jsr twez
        bcs tczas
        cmp #13
        beq +
        cmp #32
        bcc -
        cpy #3
        bcs -
        sta tlinia,y
        iny
        bne -
+       cpy #2                  ; o wyniku decyduja dwa pierwsze znaki
        bcc tpwiersz
        ldx #0
-       lda tkody,x
        beq tpwiersz            ; zwykly komunikat, czytamy dalej
        cmp tlinia
        bne +
        lda tkody+1,x
        cmp tlinia+1
        bne +
        cpx #4                  ; C=1 dla kodow bledu
        lda #2
        rts
+       inx
        inx
        bne -
tkody   .text "OKCONOERBU", 0   ; OK, CONNECT, NO ..., ERROR, BUSY

tnazwa  ldy #0                  ; serwer albo serwer:port
-       lda uhost,y
        beq +
        jsr tnadaj
        bcs ++
        iny
        bne -
+       clc
+       rts

twyslij lda tteksty,x           ; tekst od X do zera
        beq +
        jsr tnadaj
        bcs ++
        inx
        bne twyslij
+       clc
+       rts

; wysyla A; C=1: karta nie przyjmuje danych. Zachowuje X i Y
tnadaj  pha
        lda T_STAN
        and #$10
        bne tnmoz
        stx tx
        jsr tzegar
-       lda T_STAN
        and #$10
        bne +
        jsr tminelo
        cmp #1
        bcc -
        ldx tx
        pla
        rts
+       ldx tx
tnmoz   pla
        sta T_DANE
        clc
        rts

; C=0: A = bajt; C=1: ok. 25 s ciszy (karta moze dopiero czekac na DHCP)
twez    lda T_STAN
        and #8
        bne +
        jsr tzegar
-       lda T_STAN
        and #8
        bne +
        jsr tminelo
        cmp #6
        bcc -
        rts
+       lda T_DANE
        clc
        rts

; pomija wszystko, az przez A/60 s nic nie przyjdzie
toproznij
        sta tcisza
todp    jsr tzegar
-       lda T_STAN
        and #8
        beq +
        lda T_DANE
        jmp todp
+       jsr tminelo
        cmp #0
        bne +
        cpx tcisza
        bcc -
+       rts

; Firmware (0.9.1) nie zwalnia gniazda, gdy polaczenie zamknal serwer, a gniazd jest 8: po kilkunastu
; stronach ATDT odpowiadaloby juz tylko NO ANSWER. Zwalnia je wyjscie z trybu przegladarki karty.
; C=1: karta nie przyjmuje danych
tzwolnij
        ldx #ta_przegl-tteksty
        jsr twyslij
        bcs tzwk
        lda #4                  ; lista polecen przegladarki
        jsr toproznij
        ldx #ta_wyjdz-tteksty
        jsr twyslij
        bcs tzwk
        ldy #3                  ; echo i komunikat koncza sie trzecim RETURN
        jsr tzegar
-       lda T_STAN
        and #8
        beq +
        lda T_DANE
        cmp #13
        bne -
        dey
        bne -
        clc
        rts
+       jsr tminelo
        cmp #0
        bne +
        cpx #60
        bcc -
+       clc
tzwk    rts

; +++ z sekunda ciszy przed i po
trozlacz
        lda #75
        jsr toproznij
        ldx #ta_plusy-tteksty
        jsr twyslij
        lda #90
        jmp toproznij

; odbiera odpowiedz HTTP: do pelnej strony, rozlaczenia albo ok. 13 s ciszy
todbierz
        lda #0
        sta unagl
        sta cel
        lda #>PAKIET
        sta cel+1
tonag   jsr tbajt               ; naglowki koncza dwa konce wiersza z rzedu
        bcs tokon
        cmp #13
        beq tonag
        cmp #10
        beq +
        lda #0
        sta unagl
        beq tonag
+       inc unagl
        lda unagl
        cmp #2
        bne tonag
        ldy #0
totresc lda T_STAN              ; najczestszy przypadek bez skoku do procedury
        and #8
        beq +
        lda T_DANE
        jmp ++
+       jsr tbajt
        bcs tokon
+       sta (cel),y
        inc cel
        bne totresc
        inc cel+1
        lda cel+1
        cmp #>(PAKIET+ROZMIAR)
        bne totresc
        sty unagl
        jsr tzegar              ; serwer konczy polaczenie: karta dopisuje "NO CARRIER"
-       lda T_STAN
        and #8
        beq +
        lda T_DANE
        ldx unagl
        bne todalej
        cmp #'N'                ; inny znak: po drodze zginal bajt i strona jest przesunieta
        bne tozla
        inc unagl
todalej cmp #13
        beq topelna
+       jsr tminelo
        cmp #0
        bne topelna
        cpx #60
        bcc -
topelna lda #2                  ; C=1 i kod inny niz 1: koniec danych
        sec
tokon   cmp #1
        beq +
        lda cel
        sta rozm
        lda cel+1
        sec
        sbc #>PAKIET
        sta rozm+1
        clc
+       rts

tozla   lda #2
        sec
        rts

; C=0: A = bajt; C=1: A = 1 cisza, 2 serwer rozlaczyl. Zmienia X
tbajt   lda T_STAN
        and #8
        bne tbaj
        jsr tzegar
-       lda T_STAN
        and #8
        bne tbaj
        bit T_STAN
        bvs +
        jsr tminelo
        cmp #3
        bcc -
        lda #1
        rts
+       lda #2
        sec
        rts
tbaj    lda T_DANE
        clc
        rts

tzegar  sei                     ; zegar KERNAL-a, 1/60 s
        lda $a2
        sta ut0
        lda $a1
        sta ut0+1
        cli
        rts
tminelo sei                     ; X = mlodszy, A = starszy bajt uplynietego czasu
        lda $a2
        sec
        sbc ut0
        tax
        lda $a1
        sbc ut0+1
        cli
        rts

; rozklada url na uhost (razem z portem) i tsciezka; C=1: to nie jest http://
trozbierz
        ldx #6
-       lda url,x
        cmp u_http,x
        bne trzle
        dex
        bpl -
        ldx #7
        ldy #0
        sty tport
-       lda url,x
        beq trzle
        cmp #'/'
        beq trkon
        cmp #':'
        bne +
        inc tport
+       sta uhost,y
        inx
        iny
        bne -
trzle   sec
        rts
trkon   lda #0
        sta uhost,y
        stx tsciezka
        cpy #0
        beq trzle
        clc
        rts

u_http  .text "http://"
tteksty
ta_echo .text "ate0"
ta_cr   .text 13, 0
ta_siec .text "atc", 13, 0
ta_przegl .text "atbrowse", 13, 0
ta_wyjdz .text "x", 13, 0
ta_dzwon .text "atdt", 0
ta_port80 .text ":80", 13, 0
ta_plusy .text "+++", 0
ta_get  .text "GET ", 0
ta_host .text " HTTP/1.0", 13, 10, "Host: ", 0
ta_koniec .text 13, 10, "Connection: close", 13, 10, 13, 10, 0
tgotowy .byte 0                 ; 1 = modem ustawiony
tport   .byte 0                 ; 1 = adres zawiera port
tsciezka .byte 0
tcisza  .byte 0
tx      .byte 0
tlinia  .byte 0, 0, 0
        .endif

; --- adres konwertera na dyskietce ----------------------------------------
wczytaj_adres
        jsr plik
        lda #0
        ldx #<edycja
        ldy #>edycja
        jsr LOAD
        bcs +
        lda edycja+79           ; tylko plik z naszym zakonczeniem
        bne +
        lda edycja
        beq +
        jsr przepisz_adres
+       rts

przepisz_adres
        ldx #79
-       lda edycja,x
        sta serwer,x
        dex
        bpl -
        rts

plik    lda #0
        tax
        jsr SETBNK
        lda #5
        ldx #<nplik
        ldy #>nplik
        jsr SETNAM
        lda #1
        ldx stacja
        ldy #0
        jmp SETLFS

; C=0: zapisano
zapisz_adres
        lda #0
        tax
        jsr SETBNK
        lda #8                  ; najpierw kasujemy stary plik
        ldx #<nkasuj
        ldy #>nkasuj
        jsr kanal15
        jsr CLRCHN
        lda #15
        jsr CLOSE
        jsr plik
        lda #<serwer
        sta zr
        lda #>serwer
        sta zr+1
        lda #zr
        ldx #<(serwer+80)
        ldy #>(serwer+80)
        jsr SAVE
        bcs zaprts
        lda #0                  ; stan stacji: musi byc "00"
        jsr kanal15
        bcs zapzle
        ldx #15
        jsr CHKIN
        bcs zapzle
        jsr BASIN
        sta tmp
        jsr BASIN
        ora tmp
        pha
-       jsr READST
        bne +
        jsr BASIN
        jmp -
+       jsr zamknij
        pla
        cmp #'0'
        beq +
        sec
        rts
+       clc
zaprts  rts
zapzle  jsr zamknij
        sec
        rts
zamknij jsr CLRCHN
        lda #15
        jmp CLOSE
kanal15 jsr SETNAM
        lda #15
        ldx stacja
        ldy #15
        jsr SETLFS
        jmp OPEN

; --- ekrany lokalne --------------------------------------------------------
; A/Y = lista: wiersz, kolumna, kolor, tekst, 0 ... $ff
ekskladaj sta zr
        sty zr+1
        lda #>EKRAN
        sta ekp
        lda #4
        sta ekd
        lda #' '                ; czysty ekran
        ldx #0
-       sta EKRAN,x
        sta EKRAN+256,x
        sta EKRAN+512,x
        sta EKRAN+768,x
        inx
        bne -
        lda #BIALY
-       sta EKRAN+1024,x
        sta EKRAN+1280,x
        sta EKRAN+1536,x
        sta EKRAN+1792,x
        inx
        bne -
eknap   jsr ekbajt
        cmp #$ff
        beq ekkon
        tax                     ; wiersz -> adres
        lda #0
        sta cel
        lda ekp
        sta cel+1
        cpx #0
        beq +
-       lda cel
        clc
        adc #40
        sta cel
        bcc ek1
        inc cel+1
ek1     dex
        bne -
+       jsr ekbajt              ; kolumna
        clc
        adc cel
        sta cel
        bcc +
        inc cel+1
+       jsr ekbajt
        sta tmp
        ldy #0
-       jsr ekbajt
        cmp #0
        beq eknap
        sta (cel),y
        lda cel+1
        pha
        clc
        adc ekd
        sta cel+1
        lda tmp
        sta (cel),y
        pla
        sta cel+1
        iny
        bne -
ekkon   rts
ekbajt  sty eky+1               ; nastepny bajt listy
        ldy #0
        lda (zr),y
        inc zr
        bne eky
        inc zr+1
eky     ldy #0
        rts

ekran_pokaz
        lda #>EKRAN
        ldx #TAB_WL
        jmp rysuj

pomoc_ekran
        lda #<e_pomoc
        ldy #>e_pomoc
        jsr ekskladaj
        ldx #0                  ; adres konwertera, do 38 znakow
-       lda serwer,x
        beq +
        sta EKRAN+19*40+1,x
        lda #ZIELONY
        sta EKRAN+1024+19*40+1,x
        inx
        cpx #38
        bne -
+       ldx #0                  ; uzywany modul
        ldy modul
        beq +
        ldx #12
+       ldy #0
-       lda t_moduly,x
        sta EKRAN+20*40+8,y
        lda #ZIELONY
        sta EKRAN+1024+20*40+8,y
        inx
        iny
        cpy #12
        bne -
        jmp ekran_pokaz

pomoc   jsr szybko
        jsr bez_komunikatu
        jsr pomoc_ekran
        jsr klawisz
; powrot do strony, a gdy jej nie ma: ponowne pobranie
powrot  lda mamstrone
        beq +
        jmp pokaz_strone
+       jmp pobierz

klawisz jsr wolno
-       jsr GETIN
        beq -
        rts

adres_edycja
        jsr szybko
        jsr bez_komunikatu
        lda #<e_adres
        ldy #>e_adres
        jsr ekskladaj
        ldx #79
-       lda serwer,x
        sta edycja,x
        dex
        bpl -
        jsr pole
        jsr ekran_pokaz
edpetla jsr klawisz
        cmp #27                 ; ESC albo STOP
        beq powrot
        cmp #3
        beq powrot
        cmp #13
        beq edzapis
        cmp #20
        beq edkasuj
        jsr na_ascii
        bcs edpetla
        ldx eddl
        cpx #76
        bcs edpetla
        sta edycja,x
        lda #0
        sta edycja+1,x
        beq edrys
edkasuj ldx eddl
        beq edpetla
        lda #0
        sta edycja-1,x
edrys   jsr pole
        lda #8                  ; odswiezamy tylko dwa wiersze pola
        jsr edwiersz
        lda #9
        jsr edwiersz
        jmp edpetla

edzapis lda eddl
        beq edpetla
        jsr przepisz_adres
        jsr vicadres
        jsr zapisz_adres
        lda #<t_niezap
        ldy #>t_niezap
        ldx #CZERW
        bcs +
        lda #<t_zapis
        ldy #>t_zapis
        ldx #ZIELONY
+       jsr komunikat
        jsr pokaz_stan
        ldy #0                  ; chwila na przeczytanie
        ldx #0
        lda #3
        sta tmp
-       inx
        bne -
        iny
        bne -
        dec tmp
        bne -
        jsr szybko
        jsr pomoc_ekran
        jmp pobierz

; A = wiersz ekranu lokalnego (0-23) do ponownego narysowania
edwiersz
        sta wiersz
        inc wiersz
        tax
        lda #0
        sta zn
        lda #>EKRAN
        sta zn+1
-       lda zn
        clc
        adc #40
        sta zn
        bcc +
        inc zn+1
+       dex
        bne -
        lda zn
        sta at
        lda zn+1
        clc
        adc #4
        sta at+1
        lda #TAB_WL
        sta tabl
        lda widoczny
        sta bufor
        jmp rwiersz

; wpisuje edycja do dwoch wierszy po 38 znakow, z kursorem "_"
pole    ldx #37
        lda #' '
-       sta EKRAN+8*40+1,x
        sta EKRAN+9*40+1,x
        dex
        bpl -
        ldx #0
-       lda edycja,x
        beq +
        jsr polezn
        inx
        cpx #76
        bne -
+       stx eddl
        cpx #76
        bcs +
        lda #'_'
        jsr polezn
+       rts
polezn  cpx #38
        bcs +
        sta EKRAN+8*40+1,x
        rts
+       sta EKRAN+9*40+1-38,x
        rts

; PETSCII z klawiatury -> ASCII; C=1: znak niedozwolony w adresie
na_ascii
        cmp #$41
        bcc +
        cmp #$5b
        bcc naml
        cmp #$c1
        bcc nazly
        cmp #$db
        bcs nazly
        and #$7f                ; z SHIFT: wielka litera
        clc
        rts
naml    ora #$20
        clc
        rts
+       cmp #$2d                ; - . / 0-9 :
        bcc nazly
        cmp #$3b
        bcs nazly
        clc
        rts
nazly   sec
        rts

; --- teksty -----------------------------------------------------------------
nazwy   .text "TVP1    TVP2    Polsat  Sport   TVP3    Kultura HistoriaPolonia Moja TG "
setka   .text "100"
t_pusty .byte 0
t_pobieram .text "Pobieram...", 0
        .if TEENSY == 1
t_brakwic .text "Brak modemu karty", 0
        .else
t_brakwic .text "Brak WiC64", 0
        .endif
t_brakult .text "Brak Ultimate", 0
t_tylkohttp .text "Tylko http://", 0
t_czas  .text "Brak odpowiedzi", 0
t_siec  .text "Błąd połączenia", 0
t_zly   .text "Zły adres serwera", 0
t_zapis .text "Zapisano", 0
        .if TEENSY == 1
t_niezap .text "Bez zapisu", 0    ; adres dziala do wylaczenia komputera
t_moduly .text "TeensyROM   "
        .else
t_niezap .text "Błąd zapisu", 0
t_moduly .text "WiC64       Ultimate II+"
        .endif
sciezka .text "/strona.php?k=", 0

e_pomoc .byte 0, 12, ZOLTY
        .text "TELEGAZETA  C128", 0
        .byte 2, 1, CYJAN
        .text "0-9", 0
        .byte 2, 13, BIALY
        .text "numer strony (100-899)", 0
        .byte 3, 1, CYJAN
        .text "lewo, prawo", 0
        .byte 3, 13, BIALY
        .text "poprzednia, następna", 0
        .byte 4, 1, CYJAN
        .text "+ -", 0
        .byte 4, 13, BIALY
        .text "podstrony (też góra, dół)", 0
        .byte 5, 1, CYJAN
        .text "HOME", 0
        .byte 5, 13, BIALY
        .text "strona 100", 0
        .byte 6, 1, CYJAN
        .text "R", 0
        .byte 6, 13, BIALY
        .text "pobierz ponownie", 0
        .byte 7, 1, CYJAN
        .text "K, Shift K", 0
        .byte 7, 13, BIALY
        .text "następny, poprzedni kanał", 0
        .byte 8, 1, CYJAN
        .text "F2 F4 F6 F8", 0
        .byte 8, 13, BIALY
        .text "TVP1, TVP2, Polsat, Sport", 0
        .byte 9, 1, CYJAN
        .text "Shift 5-8", 0
        .byte 9, 13, BIALY
        .text "TVP3, Kult., Hist., Polonia", 0
        .byte 10, 1, CYJAN
        .text "Shift 9", 0
        .byte 10, 13, BIALY
        .text "Moja TG (własne strony)", 0
        .byte 11, 1, CYJAN
        .text "F1 F3 F5 F7", 0
        .byte 11, 13, CZERW
        .text "kolorowe", 0
        .byte 11, 22, ZIELONY
        .text "przyciski", 0
        .byte 11, 32, ZOLTY
        .text "pilota", 0
        .byte 13, 1, CYJAN
        .text "H", 0
        .byte 13, 13, BIALY
        .text "ta pomoc", 0
        .byte 14, 1, CYJAN
        .text "A", 0
        .byte 14, 13, BIALY
        .text "adres konwertera", 0
        .byte 15, 1, CYJAN
        .text "X", 0
        .byte 15, 13, BIALY
        .text "koniec (reset C128)", 0
        .if TEENSY == 0
        .byte 16, 1, CYJAN
        .text "U", 0
        .byte 16, 13, BIALY
        .text "WiC64 / Ultimate II+", 0
        .endif
        .byte 18, 1, SZARY
        .text "Konwerter:", 0
        .byte 20, 1, SZARY
        .text "Moduł:", 0
        .byte 22, 1, SZARY
        .text "Na podstawie teletext-c128", 0
        .byte 23, 1, SZARY
        .text "(github.com/The8BitTheory)", 0
        .byte $ff

e_adres .byte 0, 12, ZOLTY
        .text "ADRES KONWERTERA", 0
        .byte 2, 1, BIALY
        .text "Wpisz adres folderu ze strona.php,", 0
        .byte 3, 1, BIALY
        .text "bez ukośnika na końcu, na przykład:", 0
        .byte 5, 1, CYJAN
        .text "http://10.0.1.108/telegazeta-c128", 0
        .byte 12, 1, CYJAN
        .text "RETURN", 0
        .byte 12, 9, BIALY
        .if TEENSY == 1
        .text "użyj (zapis, gdy jest stacja)", 0
        .else
        .text "zapisz na dyskietce i użyj", 0
        .endif
        .byte 13, 1, CYJAN
        .text "DEL", 0
        .byte 13, 9, BIALY
        .text "skasuj znak", 0
        .byte 14, 1, CYJAN
        .text "ESC", 0
        .byte 14, 9, BIALY
        .text "wróć bez zmian", 0
        .byte $ff

nplik   .text "ADRES"
nkasuj  .text "S0:ADRES"

; polskie litery na ekran 40-kolumnowy: ą ć ę ł ń ó ś ź ż (kody ekranowe 97-105)
vicbaza .byte 1*8, 3*8, 5*8, 12*8, 14*8, 15*8, 19*8, 26*8, 26*8
vicnakl .byte 0, 0, 0, 0, 0, 0, 0, $06
        .byte $0c, $18, 0, 0, 0, 0, 0, 0
        .byte 0, 0, 0, 0, 0, 0, 0, $0c
        .byte 0, 0, 0, $1c, $38, 0, 0, 0
        .byte $0c, $18, 0, 0, 0, 0, 0, 0
        .byte $0c, $18, 0, 0, 0, 0, 0, 0
        .byte $0c, $18, 0, 0, 0, 0, 0, 0
        .byte $0c, $18, 0, 0, 0, 0, 0, 0
        .byte $18, 0, 0, 0, 0, 0, 0, 0

        .enc "vic"
        .cdef " ?", 32
        .cdef "AZ", 65
        .cdef "az", 1
        .cdef "ąą", 97
        .cdef "ćć", 98
        .cdef "ęę", 99
        .cdef "łł", 100
        .cdef "ńń", 101
        .cdef "óó", 102
        .cdef "śś", 103
        .cdef "źź", 104
        .cdef "żż", 105
; wiersz, kolumna, kolor VIC, tekst
e_vic   .byte 0, 12, 7
        .text "TELEGAZETA  C128", 0
        .byte 2, 1, 3
        .text "0-9", 0
        .byte 2, 13, 1
        .text "numer strony (100-899)", 0
        .byte 3, 1, 3
        .text "lewo, prawo", 0
        .byte 3, 13, 1
        .text "poprzednia, następna", 0
        .byte 4, 1, 3
        .text "+ -", 0
        .byte 4, 13, 1
        .text "podstrony (też góra, dół)", 0
        .byte 5, 1, 3
        .text "HOME", 0
        .byte 5, 13, 1
        .text "strona 100", 0
        .byte 6, 1, 3
        .text "R", 0
        .byte 6, 13, 1
        .text "pobierz ponownie", 0
        .byte 7, 1, 3
        .text "K, Shift K", 0
        .byte 7, 13, 1
        .text "następny, poprzedni kanał", 0
        .byte 8, 1, 3
        .text "F2 F4 F6 F8", 0
        .byte 8, 13, 1
        .text "TVP1, TVP2, Polsat, Sport", 0
        .byte 9, 1, 3
        .text "Shift 5-8", 0
        .byte 9, 13, 1
        .text "TVP3, Kult., Hist., Polonia", 0
        .byte 10, 1, 3
        .text "Shift 9", 0
        .byte 10, 13, 1
        .text "Moja TG (własne strony)", 0
        .byte 11, 1, 1
        .text "Kolorowe przyciski:", 0
        .byte 12, 1, 10
        .text "F1 czerwony", 0
        .byte 12, 20, 5
        .text "F3 zielony", 0
        .byte 13, 1, 7
        .text "F5 żółty", 0
        .byte 13, 20, 3
        .text "F7 niebieski", 0
        .byte 15, 1, 3
        .text "H", 0
        .byte 15, 13, 1
        .text "pomoc na ekranie 80 kolumn", 0
        .byte 16, 1, 3
        .text "A", 0
        .byte 16, 13, 1
        .text "adres konwertera", 0
        .byte 17, 1, 3
        .text "X", 0
        .byte 17, 13, 1
        .text "koniec (reset C128)", 0
        .if TEENSY == 0
        .byte 18, 1, 3
        .text "U", 0
        .byte 18, 13, 1
        .text "WiC64 / Ultimate II+", 0
        .endif
        .byte 20, 1, 15
        .text "Konwerter:", 0
        .byte 22, 1, 15
        .text "Moduł:", 0
        .byte 24, 1, 15
        .text "Na podstawie teletext-c128", 0
        .byte $ff
        .if TEENSY == 1
v_moduly .text "TeensyROM   "
        .else
v_moduly .text "WiC64       Ultimate II+"
        .endif
        .enc "pl"

; --- zmienne ----------------------------------------------------------------
stacja  .byte 8
widoczny .byte 0
kanal   .byte '1'
strona  .text "100"
podstr  .byte 1
podstron .byte 1
nowa    .byte 0, 0, 0
wpis    .byte 0
mamstrone .byte 0
kodbl   .byte 0
modul   .byte 0                 ; 0 = WiC64, 1 = Ultimate
umaska  .byte 0
uwart   .byte 0
ut0     .word 0
utcisza .word 0
ugniazdo .byte 0
unagl   .byte 0                 ; 0-1: naglowki HTTP, 2: tresc
ustat   .byte 0, 0
uport   .word 0
usciezka .byte 0
utmp    .byte 0
uhost   .fill 78, 0
czas    .byte 0
rozm    .word 0
odpow   .byte 0, 0, 0
eddl    .byte 0
ekp     .byte 0
ekd     .byte 0
kolkom  .byte BIALY
tekkom  .fill 17, 32
godzina .fill 5, 32
pasek   .fill 40, 32
paseka  .fill 40, BIALY
edycja  .fill 80, 0
serwer  .binary "build/adres.bin"
zapyt   .byte 'R', $01, 0, 0    ; WiC64: HTTP GET
url     .fill 130, 0

; Zestaw sluzy tylko do zbudowania TAB_WL na starcie, wiec moze zachodzic na ZNVIC.
font    .binary "build/font.bin"
koniec
        .cerror font > ZNVIC, "Program wchodzi na zestaw znakow VIC"
        .cerror koniec > PAKIET, "Program wchodzi na pakiet"
