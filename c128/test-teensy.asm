; Program testowy: czy C128 w trybie 128 pobierze telegazete przez siec TeensyROM.
; Budowanie: php c128/buduj-test-teensy.php [adres konwertera]
; W ustawieniach karty Special IO musi byc ustawione na "Swift-Turbo/Modem" albo "Swift-Turbo No Web".
;
; Rejestry i polecenia wg dokumentacji i zrodel TeensyROM, Travis Smith (licencja MIT):
;   https://github.com/SensoriumEmbedded/TeensyROM

        .cpu "6502"

ACDANE  = $de00                 ; odczyt i zapis bajtu
ACSTAN  = $de01                 ; 6 = brak polaczenia, 4 = mozna wysylac, 3 = jest bajt; zapis = reset
ACPOL   = $de02
ACSTER  = $de03
ACTURBO = $de07                 ; Turbo232: 0 = 230400 bit/s

PAKIET  = $4000
ROZMIAR = 6656

zt      = $fa                   ; wskaznik tekstu
zc      = $fc                   ; wskaznik zapisu

BASIN   = $ffcf
BSOUT   = $ffd2
GETIN   = $ffe4
MMU     = $ff00
ZEGAR   = $a1                   ; zegar KERNAL-a: starszy, mlodszy bajt ($a2)

        .enc "asc"
        .cdef " ~", 32
        .enc "pet"
        .cdef " @", 32
        .cdef "az", $41
        .cdef "AZ", $c1

druk    .macro
        lda #<\1
        ldy #>\1
        jsr tekst
        .endm

        * = $1c01
        .word koniecb, 10
        .byte $9e
        .byte '0'+start/1000, '0'+(start/100)%10, '0'+(start/10)%10, '0'+start%10
        .byte 0
koniecb .word 0

start   lda #$0e                ; RAM do $bfff, KERNAL i I/O
        sta MMU
        cld
od_nowa #druk t_tytul
        lda #<adres
        ldy #>adres
        jsr ascii
        #druk t_nl
        lda $fffc               ; wektor startu KERNAL-a: $3d w trybie 128, $e2 w trybie 64
        sta tryb
        cmp #$3d
        beq +
        #druk t_tryb64
        jmp ++
+       #druk t_tryb128
+
        jsr test
        bcs +
        #druk t_dobrze
        jmp menu
+       pha                     ; numer kroku, na ktorym test stanal
        #druk t_zle
        pla
        ora #'0'
        jsr BSOUT
        #druk t_nl
menu    #druk t_menu
-       jsr GETIN
        beq -
        cmp #$0d
        beq powtorz
        cmp #$58                ; X
        beq wyjscie
        cmp #$41                ; A
        bne -
        jsr nowy_adres
powtorz jmp od_nowa
wyjscie #druk t_nl
        lda tryb
        cmp #$3d
        beq +
        #druk t_dalej
+
        lda #0
        sta MMU
        rts

; --- test: C=0 dobrze, C=1 blad, A = numer kroku ---------------------------
test    #druk t_krok1
        ldx #$1e                ; rejestr sterujacy ma zapamietac obie wartosci
        stx ACSTER
        lda ACSTER
        sta wid1
        ldx #$10                ; 8 bitow, predkosc z rejestru Turbo232
        stx ACSTER
        lda ACSTER
        sta wid2
        lda #0
        sta ACTURBO
        lda ACTURBO
        sta wid3
        lda wid1
        jsr hex
        lda #' '
        jsr BSOUT
        lda wid2
        jsr hex
        lda #' '
        jsr BSOUT
        lda wid3
        jsr hex
        lda wid1
        cmp #$1e
        bne tbrak
        lda wid2
        cmp #$10
        bne tbrak
        lda wid3
        cmp #$04
        beq +
tbrak   #druk t_brak
        lda #1
        sec
        rts
+       #druk t_ok

        #druk t_krok2
        lda #$0b                ; odbior bez przerwan NMI, RTS i DTR wlaczone
        sta ACPOL
        jsr oproznij
        lda #0
        sta pokaz
        lda #<a_echo
        ldy #>a_echo
        jsr polecenie
        bcs krok2z
        lda #1                  ; wersja firmware: kazdy wiersz
        sta pokaz
        lda #<a_info
        ldy #>a_info
        jsr polecenie
        bcs krok2z
        lda #2                  ; siec: tylko wiersz z adresem IP
        sta pokaz
        lda #<a_siec
        ldy #>a_siec
        jsr polecenie
        bcc +
krok2z  jsr blad_wiersz
        lda linia
        beq bezrady
        #druk t_kabel
bezrady lda #2
        sec
        rts

+       #druk t_krok3
        jsr rozbierz
        bcc +
        #druk t_zlyadr
        lda #3
        sec
        rts
+       jsr pobranie
        bcs tkon
        lda suma
        sta suma1
        lda suma+1
        sta suma1+1
        #druk t_krok4
        jsr pobranie
        bcs tkon
        lda suma
        cmp suma1
        bne +
        lda suma+1
        cmp suma1+1
        bne +
        #druk t_zgodne
        clc
        rts
+       #druk t_rozne
        lda #5
        sec
tkon    rts

; laczy sie, pobiera strone i ja sprawdza; C=1: A = numer kroku
pobranie
        lda #0
        sta pokaz
        jsr polacz
        bcc +
        jsr blad_wiersz
        lda #3
        sec
        rts
+       jsr zapytanie
        bcs pob4
        jsr odbierz
        php
        jsr oproznij            ; zostaje jeszcze "NO CARRIER"
        plp
        bcs pob4
        jsr sprawdz
        bcs pob4
        rts
pob4    lda #4
        sec
        rts

; --- modem --------------------------------------------------------------------
; A = bajt; C=1: karta nie przyjmuje danych
nadaj   pha
        lda ACSTAN
        and #$10
        bne +
        jsr zegar_start
-       lda ACSTAN
        and #$10
        bne +
        jsr minelo
        cmp #2
        bcc -
        pla
        sec
        rts
+       pla
        sta ACDANE
        clc
        rts

; tekst A/Y zakonczony zerem
nadajt  sta zt
        sty zt+1
        ldy #0
-       lda (zt),y
        beq +
        jsr nadaj
        bcs ++
        iny
        bne -
+       clc
+       rts

; C=0: A = bajt; C=1: ok. 25 s ciszy. Zachowuje X i Y
wez     lda ACSTAN
        and #$08
        bne wezj
        stx wezx
        jsr zegar_start
-       lda ACSTAN
        and #$08
        bne +
        jsr minelo
        cmp #6
        bcc -
        ldx wezx
        rts
+       ldx wezx
wezj    lda ACDANE
        clc
        rts

; czyta i pomija wszystko, az nic nie przyjdzie przez ok. 0,5 s
oproznij
        jsr zegar_start
-       lda ACSTAN
        and #$08
        beq +
        lda ACDANE
        jmp oproznij
+       jsr minelo
        cmp #0
        bne +
        cpx #30
        bcc -
+       rts

; polecenie AT z A/Y; czeka na odpowiedz OK. C=1: inna odpowiedz albo cisza
polecenie
        jsr nadajt
        bcs polcisz
odpwier jsr wiersz
        bcs polcisz
        ldx #0                  ; wiersz konczacy odpowiedz?
-       lda a_kody,x
        beq pokazw
        ldy #0
-       lda a_kody,x
        cmp #1
        beq znany
        cmp linia,y
        bne +
        inx
        iny
        bne -
+
-       lda a_kody,x            ; do konca tego kodu
        inx
        cmp #1
        bne -
        inx                     ; pomin znacznik
        jmp ---
znany   lda a_kody+1,x
        cmp #2                  ; 2 = powodzenie, 3 = blad
        beq +
        sec
        rts
+       clc
        rts
polcisz lda #0
        sta linia
        sec
        rts
pokazw  lda pokaz
        beq odpwier
        cmp #1
        beq +
        lda linia+1             ; " Local IP: ..."
        cmp #$cc
        bne odpwier
+       #druk t_wciecie
        #druk linia
        #druk t_nl
        jmp odpwier

; niepusty wiersz odpowiedzi do "linia", najwyzej 34 znaki
wiersz  ldy #0
-       jsr wez
        bcs +
        cmp #$0d
        beq wkon
        cmp #$20
        bcc -
        cpy #34
        bcs -
        sta linia,y
        iny
        bne -
wkon    cpy #0
        beq -
        lda #0
        sta linia,y
        clc
+       rts

blad_wiersz
        lda linia
        bne +
        #druk t_cisza
        rts
+       #druk t_wciecie
        #druk linia
        #druk t_nl
        rts

; --- siec -------------------------------------------------------------------
; rozklada "adres" na serwer (serwer:port) i sciezke; C=1 gdy nie jest to http://
rozbierz
        ldx #6
-       lda adres,x
        cmp a_http,x
        bne rzle
        dex
        bpl -
        ldx #7
        ldy #0
        sty jestport
-       lda adres,x
        beq +
        cmp #'/'
        beq +
        cmp #':'
        bne rzn
        inc jestport
rzn     sta serwer,y
        inx
        iny
        bne -
+       stx sciezka
        cpy #0
        beq rzle
        lda #0
        sta serwer,y
        clc
        rts
rzle    sec
        rts

polacz  lda #<a_dzwon
        ldy #>a_dzwon
        jsr nadajt
        bcs pcisz
        lda #<serwer
        ldy #>serwer
        jsr nadajt
        bcs pcisz
        lda jestport
        bne +
        lda #<a_port80          ; bez portu karta wybralaby 6400
        ldy #>a_port80
        jsr nadajt
        bcs pcisz
+       lda #<a_cr
        ldy #>a_cr
        jsr polecenie
        bcs +
        jsr zegar_start         ; karta potwierdza polaczenie bitem DCD
-       bit ACSTAN
        bvc pjest
        jsr minelo
        cmp #1
        bcc -
pcisz   lda #0
        sta linia
        sec
        rts
pjest   clc
+       rts

zapytanie
        lda #<a_get
        ldy #>a_get
        jsr nadajt
        bcs zapk
        lda sciezka
        clc
        adc #<adres
        pha
        lda #0
        adc #>adres
        tay
        pla
        jsr nadajt
        bcs zapk
        lda #<a_strona
        ldy #>a_strona
        jsr nadajt
        bcs zapk
        lda #<serwer
        ldy #>serwer
        jsr nadajt
        bcs zapk
        lda #<a_koniec
        ldy #>a_koniec
        jsr nadajt
        bcc +
zapk    #druk t_cisza
        sec
+       rts

; odbiera odpowiedz: do pelnej strony, zerwania polaczenia albo ciszy
odbierz lda #0
        sta ile
        sta ile+1
        sta linia+38
        sta naglowek            ; 0-1: naglowki HTTP, 2: tresc
        sta nlin
        lda #<PAKIET
        sta zc
        lda #>PAKIET
        sta zc+1
        jsr zegar_start
        lda t0
        sta tpocz
        lda t0+1
        sta tpocz+1
odb     lda ACSTAN
        and #$08
        beq odnic
odbj    lda ACDANE
        jsr bajt
        lda ile+1
        cmp #>ROZMIAR
        bcc odb
odkon   lda tpocz
        sta t0
        lda tpocz+1
        sta t0+1
        jsr minelo
        stx czas
        sta czas+1
        clc
        rts
odnic   jsr zegar_start
-       lda ACSTAN
        and #$08
        bne odbj
        bit ACSTAN
        bvs +                   ; serwer rozlaczyl
        jsr minelo
        cmp #4
        bcc -
        #druk t_cisza
        sec
        rts
+       jsr minelo              ; na koniec karta dopisuje "NO CARRIER", 11 znakow
        cpx #30
        bcc -
        lda ile
        sec
        sbc #11
        tax
        lda ile+1
        sbc #0
        bcc odkon
        sta ile+1
        stx ile
        jmp odkon

; jeden bajt odpowiedzi HTTP
bajt    ldx naglowek
        cpx #2
        beq tresc
        ldx nlin                ; pierwszy wiersz do pokazania
        cpx #38
        bcs +
        sta linia,x
        cmp #$0d
        bne bnl
        lda #0
        sta linia,x
        ldx #37
        lda #$0d
bnl     inx
        stx nlin
+       cmp #$0d
        beq bkon
        cmp #$0a
        beq +
        lda #0
        sta naglowek
bkon    rts
+       inc naglowek            ; dwa konce wiersza z rzedu = koniec naglowkow
        rts
tresc   ldy #0
        sta (zc),y
        inc zc
        bne +
        inc zc+1
+       inc ile
        bne bkon
        inc ile+1
        rts

; suma kontrolna kolorow i zestawu znakow (bez godziny pobrania)
sumuj   lda #0
        sta suma
        sta suma+1
        sta zc
        lda #>(PAKIET+1024)
        sta zc+1
        ldy #0
-       lda suma                ; suma = suma*2 (z przeniesieniem w kolo) + bajt
        asl a
        rol suma+1
        adc (zc),y
        sta suma
        bcc +
        inc suma+1
+       iny
        bne -
        inc zc+1
        lda zc+1
        cmp #>(PAKIET+ROZMIAR)
        bne -
        rts

; --- zegar --------------------------------------------------------------------
zegar_start
        sei
        lda ZEGAR+1
        sta t0
        lda ZEGAR
        sta t0+1
        cli
        rts

minelo  sei                     ; X = mlodszy, A = starszy bajt uplynietego czasu
        lda ZEGAR+1
        sec
        sbc t0
        tax
        lda ZEGAR
        sbc t0+1
        cli
        rts

sprawdz #druk t_wciecie
        lda #<linia
        ldy #>linia
        jsr ascii
        #druk t_bajty
        lda ile
        ldy ile+1
        jsr liczba
        #druk t_z
        #druk t_czas
        lda czas                ; 1/60 s -> 1/10 s
        sta tmp
        lda czas+1
        sta tmp+1
        lda #6
        jsr dziel
        lda #10                 ; sekundy i dziesiate
        jsr dziel
        pha
        lda tmp
        ldy tmp+1
        jsr liczba
        lda #','
        jsr BSOUT
        pla
        ora #'0'
        jsr BSOUT
        #druk t_sek
        lda ile+1
        cmp #>ROZMIAR
        bne sprzle
        lda PAKIET+960
        cmp #$54                ; T
        bne sprzle
        lda PAKIET+961
        cmp #$47                ; G
        bne sprzle
        #druk t_strona
        ldx #0
-       lda PAKIET+965,x
        jsr BSOUT
        inx
        cpx #3
        bne -
        #druk t_godz
        ldx #0
-       lda PAKIET+1002,x
        jsr BSOUT
        inx
        cpx #5
        bne -
        #druk t_suma
        jsr sumuj
        lda suma+1
        jsr hex
        lda suma
        jsr hex
        #druk t_nl
        lda PAKIET+963
        beq +
        #druk t_nadawca
+       clc
        rts
sprzle  #druk t_niepakiet
        sec
        rts

; --- adres z klawiatury -----------------------------------------------------
nowy_adres
        #druk t_wpisz
        ldx #0
-       jsr BASIN
        cmp #$0d
        beq +
        cpx #76
        bcs -
        cmp #$41                ; PETSCII -> ASCII, zawsze male litery
        bcc naz
        cmp #$5b
        bcc namale
        cmp #$c1
        bcc naz
        cmp #$db
        bcs naz
        and #$7f
namale  ora #$20
naz     sta nowy,x
        inx
        bne -
+       #druk t_nl
        cpx #0
        beq nakon
-       dex                     ; bez spacji i ukosnika na koncu
        bmi nakon
        lda nowy,x
        cmp #' '
        beq -
        cmp #'/'
        beq -
        inx
        lda #0
        sta nowy,x
-       lda nowy,x
        sta adres,x
        dex
        bpl -
nakon   rts

; --- wypisywanie ------------------------------------------------------------
tekst   sta zt                  ; PETSCII zakonczony zerem
        sty zt+1
        ldy #0
-       lda (zt),y
        beq +
        jsr BSOUT
        iny
        bne -
        inc zt+1
        bne -
+       rts

ascii   sta zt                  ; ASCII zakonczony zerem
        sty zt+1
        ldy #0
-       lda (zt),y
        beq +
        jsr znak
        iny
        bne -
+       rts

znak    cmp #$20                ; ASCII -> PETSCII, bez znakow sterujacych
        bcc znkon
        cmp #$7b
        bcs znkon
        cmp #$61
        bcc +
        and #$df                ; a-z -> $41-$5a
        jmp BSOUT
+       cmp #$41
        bcc +
        cmp #$5b
        bcs +
        ora #$80                ; A-Z -> $c1-$da
+       jmp BSOUT
znkon   rts

hex     pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr hexc
        pla
        and #15
hexc    cmp #10
        bcc +
        adc #$c1-10-'0'-1       ; C=1
+       adc #'0'
        jmp BSOUT

; liczba dziesietna: A = mlodszy, Y = starszy bajt
liczba  sta tmp
        sty tmp+1
        lda #0
        sta zera
        ldx #4
licz1   ldy #0
-       lda tmp
        sec
        sbc p10l,x
        pha
        lda tmp+1
        sbc p10h,x
        bcc +
        sta tmp+1
        pla
        sta tmp
        iny
        bne -
+       pla
        tya
        bne +
        cpx #0
        beq +
        bit zera
        bpl licz2
+       lda #$80
        sta zera
        tya
        ora #'0'
        jsr BSOUT
licz2   dex
        bpl licz1
        rts
; tmp = tmp / A, w A reszta
dziel   sta cyfra
        lda #0
        ldx #16
-       asl tmp
        rol tmp+1
        rol a
        cmp cyfra
        bcc +
        sbc cyfra
        inc tmp
+       dex
        bne -
        rts

p10l    .byte <1, <10, <100, <1000, <10000
p10h    .byte >1, >10, >100, >1000, >10000

; --- teksty -----------------------------------------------------------------
        .enc "asc"
a_http  .text "http://"
a_echo  .text "ate0", 13, 0
a_info  .text "ati", 13, 0
a_siec  .text "atc", 13, 0
a_dzwon .text "atdt", 0
a_port80 .text ":80", 0
a_cr    .text 13, 0
a_get   .text "GET ", 0
a_strona .text "/strona.php?k=1&s=100&p=01 HTTP/1.0", 13, 10, "Host: ", 0
a_koniec .text 13, 10, "Connection: close", 13, 10, 13, 10, 0
; kody modemu: poczatek wiersza, 1, wynik (2 = powodzenie, 3 = blad)
a_kody  .text "OK", 1, 2, "CONNECT", 1, 2, "NO ", 1, 3, "ERROR", 1, 3, "BUSY", 1, 3, 0

        .enc "pet"
t_tytul .byte $93, $0e          ; czysty ekran, male i wielkie litery
        .text "TEST TEENSYROM - telegazeta C128", 13, 0
t_nl    .byte 13, 0
t_krok1 .text "1. Modem: ", 0
t_ok    .text " - jest", 13, 0
t_brak  .text " - brak", 13
        .text "   W ustawieniach TeensyROM wybierz", 13
        .text "   Special IO: Swift-Turbo/Modem", 13, 0
t_tryb128 .text "C128 w trybie 128", 13, 0
t_tryb64 .text "Tryb 64 - sprawdzam sama siec", 13, 0
t_dalej .text "Test w trybie 128: nacisnij RESET", 13
        .text "i wpisz SYS ", '0'+start/1000, '0'+(start/100)%10, '0'+(start/10)%10, '0'+start%10, 13, 0
t_kabel .text "   Sprawdz kabel sieciowy i DHCP", 13, 0
t_krok2 .text "2. Karta i siec", 13, 0
t_wciecie .text "   ", 0
t_cisza .text "   Brak odpowiedzi", 13, 0
t_krok3 .text "3. Pobranie strony 100", 13, 0
t_krok4 .text "4. Drugie pobranie", 13, 0
t_zgodne .text "   Oba pobrania takie same", 13, 0
t_rozne .text "   Pobrania sie roznia", 13, 0
t_zlyadr .text "   Zly adres (musi byc http://)", 13, 0
t_bajty .text 13, "   bajtow: ", 0
t_z     .text " z 6656", 0
t_czas  .text ", czas: ", 0
t_sek   .text " s", 13, 0
t_strona .text "   strona ", 0
t_godz  .text ", godz. ", 0
t_suma  .text ", suma ", 0
t_nadawca .text "   (konwerter dziala, ale nie dostal", 13
        .text "   strony od nadawcy)", 13, 0
t_niepakiet .text "   To nie jest pakiet telegazety", 13, 0
t_dobrze .text 13, "WYNIK: WSZYSTKO DZIALA", 13, 0
t_zle   .text 13, "WYNIK: BLAD, KOD ", 0
t_menu  .text 13, "RETURN jeszcze raz, A adres, X koniec", 13, 0
t_wpisz .text 13, "Nowy adres (sam RETURN = bez zmian):", 13, 0

adres   .binary "build/adres.bin"
        .fill 4, 0

; --- zmienne (poza plikiem) ---------------------------------------------------
        * = $3000
wid1    .fill 1
tryb    .fill 1
wid2    .fill 1
wid3    .fill 1
t0      .fill 2
tpocz   .fill 2
czas    .fill 2
tmp     .fill 2
cyfra   .fill 1
zera    .fill 1
wezx    .fill 1
pokaz   .fill 1                 ; 0 = nic, 1 = kazdy wiersz, 2 = tylko adres IP
jestport .fill 1
sciezka .fill 1
ile     .fill 2
naglowek .fill 1
nlin    .fill 1
suma    .fill 2
suma1   .fill 2
linia   .fill 40
serwer  .fill 80
nowy    .fill 80
