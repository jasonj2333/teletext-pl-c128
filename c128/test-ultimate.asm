; Program testowy: czy C128 w trybie 128 pobierze telegazete przez siec Ultimate II+.
; Budowanie: php c128/buduj-test-ultimate.php [adres konwertera]
;
; Rejestry i polecenia wg dokumentacji i zrodel projektow:
; - 1541ultimate, Gideon Zweijtzer: https://github.com/GideonZ/1541ultimate
; - ultimateii-dos-lib, Scott Hutter i Francesco Sblendorio: https://github.com/xlar54/ultimateii-dos-lib

        .cpu "6502"

STER    = $df1c                 ; zapis: 1 = wykonaj, 2 = odebrane, 4 = przerwij, 8 = skasuj blad
STAN    = $df1c                 ; odczyt: 7 = dane, 6 = status, 5-4 = stan, 3 = blad
POLEC   = $df1d                 ; zapis: bajty polecenia
IDENT   = $df1d                 ; odczyt: $c9
DANE    = $df1e
STATUS  = $df1f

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
od_nowa ldx #0
        stx gniazdo_ok
        #druk t_tytul
        lda #<adres
        ldy #>adres
        jsr ascii
        #druk t_nl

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
        beq od_nowa
        cmp #$58                ; X
        beq wyjscie
        cmp #$41                ; A
        bne -
        jsr nowy_adres
        jmp od_nowa
wyjscie #druk t_nl
        lda #0
        sta MMU
        rts

; --- test: C=0 dobrze, C=1 blad, A = numer kroku ---------------------------
test    #druk t_krok1
        lda IDENT
        pha
        jsr hex
        pla
        cmp #$c9
        beq +
        #druk t_brak
        lda #1
        sec
        rts
+       #druk t_ok
        jsr uci_zeruj
        bcc +
        #druk t_zajety
        lda #1
        sec
        rts

+       #druk t_krok2
        ldx #1                  ; DOS: przedstaw sie
        ldy #1
        jsr przedstaw
        bcc +
krok2z  lda #2
        sec
        rts
+       ldx #3                  ; siec: przedstaw sie
        ldy #1
        jsr przedstaw
        bcs krok2z
        jsr adres_ip
        bcs krok2z

        #druk t_krok3
        jsr rozbierz
        bcc +
        #druk t_zlyadr
krok3z  lda #3
        sec
        rts
+       jsr polacz
        bcs krok3z
        jsr zapytanie
        bcs krok4z
        jsr odbierz
        php
        jsr zamknij
        plp
        bcs krok4z
        jsr sprawdz
        bcs krok4z
        rts
krok4z  jsr zamknij
        lda #4
        sec
        rts

; --- Command Interface ------------------------------------------------------
; czeka na stan: A = maska, X = oczekiwana wartosc; C=1 minal czas (ok. 17 s)
czekaj  sta maska
        stx wartosc
        jsr zegar_start
-       lda STAN
        and maska
        cmp wartosc
        beq +
        jsr minelo
        cmp #4                  ; 4*256 taktow zegara po 1/60 s
        bcc -
        lda #4                  ; przerwij polecenie
        sta STER
        sec
        rts
+       clc
        rts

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

; konczy to, co zostalo po poprzednim programie
uci_zeruj
        lda STAN
        and #$30
        beq +
        lda #4
        sta STER
+       lda #8
        sta STER
        lda #$35
        ldx #0
        jmp czekaj

; wykonuje polecenie zapisane juz w POLEC i czeka na odpowiedz
wykonaj lda #1
        sta STER
        lda STAN
        and #8
        beq +
        sta STER                ; skasuj blad
        sec
        rts
+       lda #$20
        tax
        jmp czekaj

; odczytuje status do "stat" i potwierdza odbior; C=1 gdy status inny niz 0x
potwierdz
        ldx #0
-       bit STAN
        bvc +
        lda STATUS
        cpx #60
        bcs -
        sta stat,x
        inx
        bne -
+       lda #0
        sta stat,x
        lda STAN
        and #$30
        pha
        lda #2
        sta STER
        pla
        cmp #$30                ; bedzie ciag dalszy: pomijamy go
        bne +
        lda #$20
        tax
        jsr czekaj
        bcs potblad
-       bit STAN
        bpl potwierdz
        lda DANE
        jmp -
+       lda #$32
        ldx #0
        jsr czekaj
        bcs potblad
        lda stat
        cmp #'0'
        bne potblad
        clc
        rts
potblad sec
        rts

; polecenie X (cel), Y (numer) bez parametrow; drukuje odpowiedz
przedstaw
        stx POLEC
        sty POLEC
        jsr wykonaj
        bcs brakodp
        #druk t_wciecie
-       bit STAN
        bpl +
        lda DANE
        jsr znak
        jmp -
+       #druk t_nl
        jsr potwierdz
        bcs zlystat
        rts
brakodp #druk t_brakodp
        sec
        rts
zlystat #druk t_wciecie
        lda #<stat
        ldy #>stat
        jsr ascii
        #druk t_nl
        sec
        rts

; --- siec -------------------------------------------------------------------
adres_ip
        lda #3
        sta POLEC
        lda #2                  ; ile interfejsow
        sta POLEC
        jsr wykonaj
        bcs brakodp
        lda DANE
        sta ile_if
        jsr potwierdz
        bcs zlystat
        lda #0
        sta nr_if
        sta mam_ip
ipnast  lda nr_if
        cmp ile_if
        bcs ipkon
        lda #3
        sta POLEC
        lda #5                  ; adres IP, maska, brama
        sta POLEC
        lda nr_if
        sta POLEC
        jsr wykonaj
        bcs brakodp
        ldx #0
-       bit STAN
        bpl +
        lda DANE
        cpx #4
        bcs -
        sta ip,x
        inx
        bne -
+       jsr potwierdz
        bcs ipinny
        lda ip
        beq ipinny
        #druk t_ip
        ldx #0
-       stx nr
        lda ip,x
        ldy #0
        jsr liczba
        ldx nr
        inx
        cpx #4
        beq +
        lda #'.'
        jsr BSOUT
        jmp -
+       #druk t_nl
        inc mam_ip
ipinny  inc nr_if
        jmp ipnast
ipkon   lda mam_ip
        bne +
        #druk t_brakip
        sec
        rts
+       clc
        rts

; rozklada "adres" na host, port i sciezke; C=1 gdy nie jest to http://
rozbierz
        ldx #6
-       lda adres,x
        cmp a_http,x
        beq +
        jmp rzle
+
        dex
        bpl -
        lda #80
        sta port
        lda #0
        sta port+1
        ldx #7
        ldy #0
-       lda adres,x
        beq +
        cmp #'/'
        beq +
        cmp #':'
        beq rport
        sta host,y
        inx
        iny
        bne -
rport   lda #0
        sta port
rcyfra  inx
        lda adres,x
        beq +
        cmp #'/'
        beq +
        sec
        sbc #'0'
        bcc rzle
        cmp #10
        bcs rzle
        sta cyfra
        lda port                ; port = port*10 + cyfra
        sta tmp
        lda port+1
        sta tmp+1
        jsr razy2
        jsr razy2
        lda port
        adc tmp
        sta port
        lda port+1
        adc tmp+1
        sta port+1
        jsr razy2
        lda port
        clc
        adc cyfra
        sta port
        bcc rcyfra
        inc port+1
        bcs rcyfra
+       lda #0
        sta host,y
        stx sciezka
        cpy #1                  ; pusty host: C=0
        bcc rzle
        clc
        rts
rzle    sec
        rts
razy2   asl port
        rol port+1
        rts

polacz  lda #3
        sta POLEC
        lda #7                  ; polaczenie TCP
        sta POLEC
        lda port
        sta POLEC
        lda port+1
        sta POLEC
        ldx #0
-       lda host,x
        sta POLEC
        beq +
        inx
        bne -
+       jsr wykonaj
        bcs polbrak
        lda DANE
        sta gniazdo
        jsr potwierdz
        php
        #druk t_polacz
        lda #<stat
        ldy #>stat
        jsr ascii
        #druk t_nl
        plp
        bcs +
        inc gniazdo_ok
        clc
+       rts
polbrak jmp brakodp

zamknij lda gniazdo_ok
        beq +
        lda #0
        sta gniazdo_ok
        lda #3
        sta POLEC
        lda #9
        sta POLEC
        lda gniazdo
        sta POLEC
        jsr wykonaj
        bcs +
-       bit STAN
        bpl zamk2
        lda DANE
        jmp -
zamk2   jsr potwierdz
+       rts

zapytanie
        lda #3
        sta POLEC
        lda #$11                ; zapis do gniazda
        sta POLEC
        lda gniazdo
        sta POLEC
        lda #<a_get
        ldy #>a_get
        jsr wyslij
        lda sciezka
        clc
        adc #<adres
        pha
        lda #0
        adc #>adres
        tay
        pla
        jsr wyslij
        lda #<a_strona
        ldy #>a_strona
        jsr wyslij
        lda #<host
        ldy #>host
        jsr wyslij
        lda #<a_koniec
        ldy #>a_koniec
        jsr wyslij
        jsr wykonaj
        bcs polbrak
-       bit STAN
        bpl +
        lda DANE
        jmp -
+       jsr potwierdz
        bcc +
        jmp zlystat
+       rts

wyslij  sta zt
        sty zt+1
        ldy #0
-       lda (zt),y
        beq +
        sta POLEC
        iny
        bne -
+       rts

; czyta gniazdo do konca strony, zamkniecia polaczenia albo 17 s ciszy
odbierz lda #0
        sta ile
        sta ile+1
        sta porcje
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
        sta tcisza+1
        lda t0
        sta tcisza
odcz    lda #3
        sta POLEC
        lda #$10                ; odczyt z gniazda, do 512 bajtow
        sta POLEC
        lda gniazdo
        sta POLEC
        lda #0
        sta POLEC
        lda #2
        sta POLEC
        jsr wykonaj
        bcc +
        jmp brakodp
+       lda DANE                ; dlugosc; $ffff = na razie nic
        sta tmp
        lda DANE
        sta tmp+1
        cmp #$ff
        beq odnic
        ora tmp
        beq odnic
        inc porcje
-       bit STAN
        bpl +
        lda DANE
        jsr bajt
        jmp -
+       jsr zegar_start
        lda t0
        sta tcisza
        lda t0+1
        sta tcisza+1
odnic   jsr potwierdz
        lda stat+1
        cmp #'1'                ; 01 = serwer zamknal polaczenie
        beq odkon
        lda stat
        cmp #'0'
        beq +
        jmp zlystat
+       lda ile+1
        cmp #>ROZMIAR
        bcs odkon
        lda tcisza
        sta t0
        lda tcisza+1
        sta t0+1
        jsr minelo
        cmp #4
        bcs +
        jmp odcz
+
        #druk t_cisza
        sec
        rts
odkon   lda tpocz
        sta t0
        lda tpocz+1
        sta t0+1
        jsr minelo
        stx czas
        sta czas+1
        clc
        rts

; jeden bajt odpowiedzi HTTP
bajt    ldx naglowek
        cpx #2
        beq tresc
        ldx nlin                ; poczatek pierwszego wiersza do pokazania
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
tresc   ldx ile+1
        cpx #>ROZMIAR           ; ROZMIAR to pelne strony po 256 bajtow
        bcs bkon
        ldy #0
        sta (zc),y
        inc zc
        bne +
        inc zc+1
+       inc ile
        bne bkon
        inc ile+1
        rts

sprawdz #druk t_wciecie
        lda #<linia
        ldy #>linia
        jsr ascii
        #druk t_bajty
        lda ile
        ldy ile+1
        jsr liczba
        #druk t_porcje
        lda porcje
        ldy #0
        jsr liczba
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
a_get   .text "GET ", 0
a_strona .text "/strona.php?k=1&s=100&p=01 HTTP/1.0", 13, 10, "Host: ", 0
a_koniec .text 13, 10, "Connection: close", 13, 10, 13, 10, 0

        .enc "pet"
t_tytul .byte $93, $0e          ; czysty ekran, male i wielkie litery
        .text "TEST ULTIMATE - telegazeta C128", 13, 0
t_nl    .byte 13, 0
t_krok1 .text 13, "1. Ultimate w trybie 128", 13, "   rejestr $DF1D = $", 0
t_ok    .text " - jest", 13, 0
t_brak  .text " - brak", 13
        .text "   W menu Ultimate wlacz Command", 13
        .text "   Interface i zapisz ustawienia.", 13, 0
t_zajety .text "   Interfejs nie odpowiada", 13, 0
t_krok2 .text 13, "2. Karta i siec", 13, 0
t_wciecie .text "   ", 0
t_ip    .text "   IP: ", 0
t_brakip .text "   Karta nie ma adresu IP", 13, 0
t_brakodp .text "   Brak odpowiedzi karty", 13, 0
t_krok3 .text 13, "3. Pobranie strony 100", 13, 0
t_zlyadr .text "   Zly adres (musi byc http://)", 13, 0
t_polacz .text "   polaczenie: ", 0
t_cisza .text "   Serwer przestal odpowiadac", 13, 0
t_bajty .text 13, "   bajtow: ", 0
t_porcje .text " z 6656, porcji: ", 0
t_czas  .text 13, "   czas: ", 0
t_sek   .text " s", 13, 0
t_strona .text "   strona ", 0
t_godz  .text ", godzina ", 0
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
maska   .fill 1
wartosc .fill 1
t0      .fill 2
tpocz   .fill 2
tcisza  .fill 2
czas    .fill 2
tmp     .fill 2
zera    .fill 1
nr      .fill 1
ile_if  .fill 1
nr_if   .fill 1
mam_ip  .fill 1
ip      .fill 4
port    .fill 2
cyfra   .fill 1
sciezka .fill 1
gniazdo .fill 1
gniazdo_ok .fill 1
ile     .fill 2
porcje  .fill 1
naglowek .fill 1
nlin    .fill 1
stat    .fill 64
linia   .fill 40
host    .fill 80
nowy    .fill 80
