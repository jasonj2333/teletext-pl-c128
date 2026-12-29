; --- Ultimate II+ (Command Interface) -------------------------------------------
; Wspolne dla programu na C128 i na C64. Na C64 cel wskazuje zmienna pakh (starszy bajt), mlodszy to <PAKIET.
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
        .if C64 != 0
        lda pakh
        .else
        lda #>PAKIET
        .endif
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
        .if C64 != 0
        sec
        sbc pakh
        cmp #>((<PAKIET)+ROZMIAR)
        bcs ukoniec
        jmp uodcisz
        .else
        cmp #>(PAKIET+ROZMIAR)
        bcc uodcisz
        .endif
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
        .if C64 != 0
        sbc pakh
        .else
        sbc #>PAKIET
        .endif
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
