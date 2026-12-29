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
        .if C64 == 0
        tax
        jsr SETBNK
        .endif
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
        .if C64 == 0
        tax
        jsr SETBNK
        .endif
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
