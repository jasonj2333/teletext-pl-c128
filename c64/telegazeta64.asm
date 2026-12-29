; Moja TG - przegladarka wlasnych stron (kanal 9 konwertera) na C64 z karta Ultimate albo Ultimate 64
; Skladnia 64tass, plik w UTF-8 (opcja -a). Budowanie: php c64/buduj.php
; Obsluga karty i pliku ADRES jest wspolna z programem na C128 (../c128/ultimate.asm, ../c128/adres.asm).
;
; Serwer przysyla gotowy obraz hires, wiec strona trafia prosto do ukrytego bufora obrazu,
; a na koniec przelaczamy bank ukladu VIC. Bufory: bank 1 ($4000) i bank 2 ($8000).

        .cpu "6502"
C64     = 1

; --- pamiec: polozenie w banku VIC ----------------------------------------
; Pod +$1000-$1fff nic nie moze lezec: w banku 2 uklad VIC widzi tam ROM znakow. Dlatego kolory,
; ktore w pakiecie sa za obrazem (+$4000, juz za bankiem), po pobraniu kopiujemy na miejsce.
B_KOL   = $0c00                 ; kolory pol
B_OBRAZ = $2000                 ; obraz; wiersz 24 (pasek stanu) rysuje program
P_KOL   = $4000                 ; kolory z pakietu
PAKIET  = $4000+B_OBRAZ-64      ; pakiet zaczyna sie naglowkiem tuz przed obrazem
ROZMIAR = 9280

; --- strona zerowa (obszar BASIC-a, ktory jest wylaczony) ---------------
zr      = $fb                   ; wskaznik zrodla
zn      = $fd                   ; wskaznik obrazu
at      = $22                   ; wskaznik kolorow
cel     = $24                   ; wskaznik zapisu
tekst   = $26                   ; wskaznik tekstu
tmp     = $28
wiersz  = $29
kolumna = $2a
kolor   = $2b
baza    = $2c                   ; $40 albo $80: bufor, po ktorym rysujemy
iks     = $2d

; --- KERNAL i uklady ----------------------------------------------------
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
U_STAN  = $df1c                 ; Ultimate: stan (odczyt), sterowanie (zapis)
U_POLEC = $df1d                 ; bajty polecenia (zapis)
U_IDENT = $df1d                 ; znak rozpoznawczy (odczyt)
U_DANE  = $df1e
U_STATUS = $df1f
U_ZNAK  = $c9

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

; kolory pola: starsze 4 bity = znak, mlodsze = tlo
BIALY   = $10
ZOLTY   = $70
CYJAN   = $30
ZIELONY = $50
TYTUL   = $76                   ; zolty na niebieskim
K_PASEK = $16                   ; bialy na niebieskim
K_PASZ  = $76
K_PASB  = $12                   ; blad: bialy na czerwonym

        * = $0801
        .word koniecb, 10
        .byte $9e
        .byte '0'+start/1000, '0'+(start/100)%10, '0'+(start/10)%10, '0'+start%10
        .byte 0
koniecb .word 0

; ========================================================================
start   lda #$36                ; RAM pod BASIC-iem, KERNAL i I/O
        sta $01
        cld
        lda $ba                 ; stacja, z ktorej wczytano program
        cmp #8
        bcs +
        lda #8
+       sta stacja
        lda #0
        jsr SETMSG              ; bez komunikatow KERNAL-a
        lda #<nmi               ; RUN/STOP+RESTORE nic nie robi
        sta $0318
        lda #>nmi
        sta $0319
        lda #0
        sta $d015
        sta widok
        jsr wczytaj_adres

        lda #$40                ; na poczatek pomoc w pierwszym buforze
        sta baza
        jsr rys_pomoc
        jsr pokaz
        lda #0
        sta $d020
        sta $d021
        lda #$38                ; kolory +$0c00, obraz +$2000
        sta $d018
        lda #$c8
        sta $d016
        lda #$3b
        sta $d011
        jsr pobierz

; --- glowna petla -------------------------------------------------------
petla   jsr GETIN
        beq petla
        cmp #'0'
        bcc +
        cmp #'9'+1
        bcs +
        jsr cyfra
        jmp petla
+       ldx wpis                ; inny klawisz przerywa wpisywanie numeru
        beq +
        ldx #0
        stx wpis
        pha
        jsr pasek
        pla
+       ldx #0
-       ldy klawisze,x
        beq petla
        cmp klawisze,x
        beq +
        inx
        bne -
+       txa
        asl a
        tax
        lda akcje,x
        sta skokad+1
        lda akcje+1,x
        sta skokad+2
skokad  jsr $ffff
        jmp petla
nmi     rti

klawisze
        .byte $2b, $11          ; + oraz kursor w dol
        .byte $2d, $91          ; - oraz kursor w gore
        .byte $1d, $9d          ; kursor w prawo, w lewo
        .byte $13, $52, $0d     ; HOME, R, RETURN
        .byte $85, $86, $87, $88 ; F1 F3 F5 F7
        .byte $48, $41, $58, 0  ; H, A, X
akcje   .word podplus, podplus, podminus, podminus
        .word nastepna, poprzednia
        .word strona100, pobierz, pobierz
        .word przyc1, przyc2, przyc3, przyc4
        .word pomoc, adres_edycja, wyjscie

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
        beq +
        jmp pasek
+       ldx #2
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
        bmi od_pierwszej

nastepna
        ldy #11
        .byte $2c
poprzednia
        ldy #8
        jsr z_naglowka          ; bez numeru w naglowku wracamy na 100
        bcs strona100
        jmp od_pierwszej

przyc1  ldy #14
        .byte $2c
przyc2  ldy #17
        .byte $2c
przyc3  ldy #20
        .byte $2c
przyc4  ldy #23
        jsr z_naglowka
        bcs cyfrak
        jmp od_pierwszej

; Y = polozenie numeru w naglowku; C=0: przepisano do strona
z_naglowka
        lda mamstrone
        beq zn_brak
        lda nagl,y
        cmp #'1'
        bcc zn_brak
        cmp #'9'
        bcs zn_brak
        ldx #0
-       lda nagl,y
        sta strona,x
        iny
        inx
        cpx #3
        bne -
        clc
        rts
zn_brak sec
        rts

wyjscie sei                     ; reset
        lda #$37
        sta $01
        jmp ($fffc)

; --- pobranie i pokazanie strony ----------------------------------------
pobierz lda #<t_pobieram
        ldy #>t_pobieram
        ldx #K_PASZ
        jsr komunikat
        jsr zloz_adres
        jsr ukryty              ; strona trafia wprost do ukrytego bufora
        clc
        adc #>(B_OBRAZ-64)
        sta pakh
        jsr ultimate
        bcc +
        jmp blad
+       lda pakh
        sta zr+1
        lda #<PAKIET
        sta zr
        ldy #63
-       lda (zr),y
        sta nagl,y
        dey
        bpl -
        lda nagl                ; czy to na pewno nasz pakiet?
        cmp #'T'
        bne zly
        lda nagl+1
        cmp #'G'
        bne zly
        lda nagl+2
        cmp #2                  ; wersja formatu
        bne zly
        lda rozm
        cmp #<(PAKIET+ROZMIAR)
        bne zly
        lda rozm+1
        cmp #>((<PAKIET)+ROZMIAR)
        bne zly

        lda #1
        sta mamstrone
        lda nagl+41
        sta podstron
        lda #0
        sta mamkom
        jsr ukryty
        sta baza
        clc                     ; kolory na miejsce
        adc #>P_KOL
        sta zr+1
        lda baza
        ora #>B_KOL
        sta at+1
        ldy #0
        sty zr
        sty at
        ldx #4
-       lda (zr),y
        sta (at),y
        iny
        bne -
        inc zr+1
        inc at+1
        dex
        bne -
        jsr rys_pasek
; pokazuje drugi bufor
zamien  lda widok
        eor #1
        sta widok
pokaz   lda $dd00
        and #$fc
        ora #2                  ; bank $4000
        ldx widok
        beq +
        eor #3                  ; bank $8000
+       sta $dd00
        rts

zly     lda #<(PAKIET+960)      ; stary konwerter przysyla pakiet dla C128: "TG" w bajcie 960
        sta zr
        lda pakh
        clc
        adc #>((<PAKIET)+960)
        sta zr+1
        ldx #6
        ldy #0
        lda (zr),y
        cmp #'T'
        bne blad2
        iny
        lda (zr),y
        cmp #'G'
        bne blad2
        dex
        bne blad2
blad    tax
blad2   lda bledyl,x
        ldy bledyh,x
        ldx #0
        stx mamstrone
        ldx #K_PASB
        jmp komunikat

bledyl  .byte 0, <t_czas, <t_siec, <t_brakult, <t_tylkohttp, <t_stary, <t_zly
bledyh  .byte 0, >t_czas, >t_siec, >t_brakult, >t_tylkohttp, >t_stary, >t_zly

; A = starszy bajt poczatku bufora, ktorego nie widac / ktory widac
ukryty  lda widok
        eor #1
        jmp +
widoczny lda widok
+       beq +
        lda #$80
        rts
+       lda #$40
        rts

zloz_adres
        ldx #0
-       lda serwer,x
        beq +
        jsr dopisz
        bne -
+       ldy #0
-       lda sciezka,y
        beq +
        jsr dopisz
        iny
        bne -
+       ldy #0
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
        rts
dopisz  sta url,x
        inx
        rts

; --- pasek stanu (wiersz 24) ------------------------------------------------
; A/Y = tekst zakonczony zerem, X = kolor
komunikat
        sta komadr
        sty komadr+1
        stx komkol
        lda #1
        sta mamkom
pasek   jsr widoczny            ; rysuje pasek na widocznym ekranie
        sta baza
rys_pasek
        ldx #39
        lda #' '
-       sta bufpas,x
        dex
        bpl -
        ldx #2                  ; numer strony albo to, co juz wpisano
-       lda strona,x
        ldy wpis
        beq +
        lda #'.'
        cpx wpis
        bcs +
        lda nowa,x
+       sta bufpas+1,x
        dex
        bpl -
        ldx #6
        lda podstr
        jsr liczba
        lda #'/'
        sta bufpas,x
        inx
        lda podstron
        jsr liczba
        lda #K_PASEK
        sta kolor
        lda mamkom
        beq +
        lda komkol
        sta kolor
        lda komadr
        ldy komadr+1
        ldx #13
        bne ++
+       lda #<t_nazwa
        ldy #>t_nazwa
        ldx #13
+       sta tekst
        sty tekst+1
        ldy #0
-       lda (tekst),y
        beq +
        sta bufpas,x
        inx
        iny
        bne -
+       lda mamstrone
        beq +
        ldx #4                  ; godzina pobrania
-       lda nagl+42,x
        sta bufpas+34,x
        dex
        bpl -
+       lda #24
        sta wiersz
        lda #0
        sta kolumna
        lda #<bufpas            ; po buforze stoi zero
        ldy #>bufpas
; pisze tekst A/Y od wiersz, kolumna
pisz    sta tekst
        sty tekst+1
        jsr miejsce
-       ldy #0
        lda (tekst),y
        beq +
        jsr rysznak
        inc tekst
        bne -
        inc tekst+1
        bne -
+       rts

; A = liczba 1-99, dopisuje do bufpas od X
liczba  ldy #'0'
-       cmp #10
        bcc +
        sbc #10
        iny
        bne -
+       pha
        tya
        cmp #'0'
        beq +
        sta bufpas,x
        inx
+       pla
        ora #'0'
        sta bufpas,x
        inx
        rts

; --- rysowanie --------------------------------------------------------------
; ustawia zn i at wedlug baza, wiersz, kolumna
miejsce ldx wiersz
        lda kolumna             ; obraz: wiersz*320 + kolumna*8
        asl a
        asl a
        asl a
        sta zn
        lda #0
        rol a
        sta zn+1
        lda zn
        clc
        adc obrl,x
        sta zn
        lda zn+1
        adc obrh,x
        ora baza
        sta zn+1
        lda koll,x              ; kolory: wiersz*40 + kolumna
        clc
        adc kolumna
        sta at
        lda kolh,x
        adc #0
        ora baza
        sta at+1
        rts
w       = range(25)
obrl    .byte <(B_OBRAZ+w*320)
obrh    .byte >(B_OBRAZ+w*320)
koll    .byte <(B_KOL+w*40)
kolh    .byte >(B_KOL+w*40)

; A = znak; rysuje i przechodzi o pole dalej
rysznak sec
        sbc #32
        sta zr
        lda #0
        sta zr+1
        asl zr
        rol zr+1
        asl zr
        rol zr+1
        asl zr
        rol zr+1
        lda zr
        clc
        adc #<font
        sta zr
        lda zr+1
        adc #>font
        sta zr+1
        ldy #7
-       lda (zr),y
        sta (zn),y
        dey
        bpl -
        iny
        lda kolor
        sta (at),y
        inc at
        bne +
        inc at+1
+       lda zn
        clc
        adc #8
        sta zn
        bcc +
        inc zn+1
+       rts

; czysci bufor: czarne tlo
czysc   lda #0
        sta zn
        sta at
        lda baza
        ora #>B_OBRAZ
        sta zn+1
        ldx #$20
        lda #0
        tay
-       sta (zn),y
        iny
        bne -
        inc zn+1
        dex
        bne -
        lda baza
        ora #>B_KOL
        sta at+1
        ldx #4
        lda #BIALY
-       sta (at),y
        iny
        bne -
        inc at+1
        dex
        bne -
        rts

; A/Y = lista: wiersz, kolumna, kolor, tekst, 0 ... $ff
lista   sta tekst
        sty tekst+1
-       ldy #0
        lda (tekst),y
        bmi +
        sta wiersz
        iny
        lda (tekst),y
        sta kolumna
        iny
        lda (tekst),y
        sta kolor
        lda tekst
        clc
        adc #3
        ldy tekst+1
        bcc lis1
        iny
lis1    jsr pisz
        inc tekst               ; za zero
        bne -
        inc tekst+1
        bne -
+       rts

; --- pomoc i adres --------------------------------------------------------
rys_pomoc
        jsr czysc
        lda #<e_pomoc
        ldy #>e_pomoc
        jsr lista
        lda #CYJAN
        sta kolor
        lda #20
        sta wiersz
        lda #1
        sta kolumna
        ldx #37                 ; adres skracamy do jednego wiersza
        lda serwer,x
        pha
        lda #0
        sta serwer,x
        lda #<serwer
        ldy #>serwer
        jsr pisz
        pla
        sta serwer+37
        rts

pomoc   jsr ukryty
        sta baza
        jsr rys_pomoc
        jsr rys_pasek
        jsr zamien
        jsr klawisz
        jsr zamien              ; w drugim buforze czeka strona
        jmp pasek
klawisz jsr GETIN
        beq klawisz
        rts

adres_edycja
        jsr ukryty
        sta baza
        jsr czysc
        lda #<e_adres
        ldy #>e_adres
        jsr lista
        ldx #79
-       lda serwer,x
        sta edycja,x
        dex
        bpl -
        lda #0                  ; pole miesci 75 znakow
        sta edycja+75
        jsr pole
        jsr zamien
edpetla jsr klawisz
        cmp #$5f                ; strzalka w lewo albo STOP
        beq edkon
        cmp #3
        beq edkon
        cmp #13
        beq edzapis
        cmp #20
        beq edkasuj
        jsr na_ascii
        bcs edpetla
        ldx eddl
        cpx #75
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
        jmp edpetla
edkon   jsr zamien
        jmp pasek
edzapis lda eddl
        beq edpetla
        jsr przepisz_adres
        jsr zapisz_adres
        lda #<t_niezap
        ldy #>t_niezap
        ldx #K_PASB
        bcs +
        lda #<t_zapis
        ldy #>t_zapis
        ldx #K_PASZ
+       jsr komunikat
        jsr uzegar              ; chwila na przeczytanie
-       lda $a2
        sec
        sbc ut0
        cmp #75
        bcc -
        jsr zamien
        jmp pobierz

; rysuje edycja w dwoch wierszach po 38 znakow, z kursorem "_"
pole    lda #ZOLTY
        sta kolor
        lda #8
        sta wiersz
        lda #1
        sta kolumna
        jsr miejsce
        ldx #0
        stx eddl
-       stx iks
        ldy eddl                ; tekst juz sie skonczyl?
        bne polesp
        lda edycja,x
        bne polezn
        inx                     ; eddl = dlugosc+1
        stx eddl
        lda #'_'
        bne polezn
polesp  lda #' '
polezn  jsr rysznak
        ldx iks
        inx
        cpx #38
        bne +
        inc wiersz
        jsr miejsce
        ldx #38
+       cpx #76
        bne -
        dec eddl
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

        .include "../c128/ultimate.asm"
        .include "../c128/adres.asm"

; --- teksty -----------------------------------------------------------------
sciezka .text "/strona.php?k=9&f=64&s=", 0
setka   .text "100"
nplik   .text "ADRES"
nkasuj  .text "S0:ADRES"
t_nazwa .text "Moja TG   H = pomoc", 0
t_pobieram .text "Pobieram...", 0
t_brakult .text "Brak Ultimate", 0
t_tylkohttp .text "Tylko http://", 0
t_czas  .text "Brak odpowiedzi", 0
t_siec  .text "Błąd połączenia", 0
t_zly   .text "Zły adres serwera", 0
t_stary .text "Stary konwerter", 0
t_zapis .text "Zapisano", 0
t_niezap .text "Bez zapisu", 0

e_pomoc .text 0, 0, TYTUL, " Moja TG - telegazeta na C64            ", 0
        .text 2, 1, ZOLTY, "0-9", 0, 2, 14, BIALY, "numer strony", 0
        .text 3, 1, ZOLTY, "kursor < >", 0, 3, 14, BIALY, "poprzednia, następna", 0
        .text 4, 1, ZOLTY, "+ -", 0, 4, 14, BIALY, "podstrony (też góra, dół)", 0
        .text 5, 1, ZOLTY, "F1 F3 F5 F7", 0, 5, 14, BIALY, "kolorowe przyciski", 0
        .text 6, 1, ZOLTY, "HOME", 0, 6, 14, BIALY, "strona 100", 0
        .text 7, 1, ZOLTY, "R, RETURN", 0, 7, 14, BIALY, "pobierz ponownie", 0
        .text 8, 1, ZOLTY, "A", 0, 8, 14, BIALY, "adres konwertera", 0
        .text 9, 1, ZOLTY, "H", 0, 9, 14, BIALY, "ta pomoc", 0
        .text 10, 1, ZOLTY, "X", 0, 10, 14, BIALY, "koniec (reset)", 0
        .text 12, 1, ZIELONY, "Potrzebne: Ultimate 64, C64 Ultimate", 0
        .text 13, 1, ZIELONY, "albo Ultimate II+ z siecią.", 0
        .text 15, 1, BIALY, "W ustawieniach karty włącz opcję", 0
        .text 16, 1, BIALY, "Command Interface.", 0
        .text 19, 1, BIALY, "Adres konwertera:", 0
        .text 22, 1, ZIELONY, "Dowolny klawisz: powrót do strony", 0
        .byte $ff
e_adres .text 0, 0, TYTUL, " Adres konwertera                       ", 0
        .text 3, 1, BIALY, "Wpisz adres katalogu ze strona.php,", 0
        .text 4, 1, BIALY, "na przykład:", 0
        .text 5, 1, CYJAN, "http://192.168.1.10/telegazeta-c128", 0
        .text 12, 1, ZOLTY, "RETURN", 0, 12, 14, BIALY, "zapisz na dyskietce", 0
        .text 13, 1, ZOLTY, "DEL", 0, 13, 14, BIALY, "usuń znak", 0
        .text 14, 1, ZOLTY, "STOP", 0, 14, 14, BIALY, "powrót bez zmian", 0
        .byte $ff

; --- zmienne ------------------------------------------------------------------
stacja  .byte 8
widok   .byte 0                 ; widoczny bufor: 0 = $4000, 1 = $8000
strona  .text "100"
podstr  .byte 1
podstron .byte 1
nowa    .byte 0, 0, 0
wpis    .byte 0
mamstrone .byte 0
mamkom  .byte 0
komadr  .word 0
komkol  .byte 0
eddl    .byte 0
bufpas  .fill 40, 32
        .byte 0
nagl    .fill 64, 0
pakh    .byte 0                 ; starszy bajt miejsca na pakiet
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
rozm    .word 0
edycja  .fill 80, 0
serwer  .binary "build/adres.bin"
zapyt   .fill 4, 0              ; +2 = dlugosc adresu
url     .fill 130, 0
font    .binary "build/font8.bin"
koniec
        .cerror koniec > $4000+B_KOL, "program wchodzi na bufor obrazu"
