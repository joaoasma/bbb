# =====================================================================
#  FOGO ESTILO DOOM em RV32I puro, SWAR (4 pixels por palavra)
#
#  - So usa: lui/auipc (via li/la), addi, add, sub, and, or, xor,
#            slli, srli, lw, sw, bne, jal (via j).
#    Nada de lb/sb, nada de shift variavel, nada de multiplicacao.
#  - Frame buffer: 20x15 pixels, 1 byte/pixel (XXRRGGBB), 75 palavras.
#    Cada linha tem exatamente 5 palavras (20 bytes).
#  - Paleta "termometro": esfriar um pixel = c & (c << 1)
#        3f branco -> 3e -> 3c amarelo -> 38 laranja
#        -> 30 vermelho -> 20 vinho -> 00 preto
#  - Uma palavra = 4 pixels processados de uma vez. Cada xorshift32
#    gera 32 bits aleatorios por palavra; de cada byte (pixel) usamos
#    3 bits:
#        bits 0-1 -> de onde o pixel herda o calor:
#                    00,10 = reto (50%), 01 = x-1 (25%), 11 = x+1 (25%)
#        bit  2   -> se esfria um degrau (50%) ou nao
#
#  - Propagacao: a linha y le a linha y+1 (ainda do quadro anterior,
#    pois o laco vai de cima para baixo) e escreve em y. O calor sobe
#    uma linha por quadro. A linha 14 e o "combustivel" (sempre branca).
#
#  - Bordas (artefato conhecido e inofensivo): como as linhas sao
#    contiguas na memoria, os lw de 16(s0) e 24(s0) nas pontas da linha
#    pegam palavras de outra linha:
#        x=0  herda o pixel 19 da propria linha y   (via 16(s0))
#        x=19 herda o pixel 0  da linha y+2         (via 24(s0))
#    A palavra de guarda no fim do frame buffer so e lida pela ultima
#    palavra da linha 13 (para nao ler fora da regiao de dados).
#
#  - Tempo (processador multiciclo, 50 MHz): delay = 8 ciclos/volta, entao
#    DELAY=0x30000 -> ~31 ms; calcular o quadro leva ~0,2 ms.
#    Resultado: ~30 quadros/s.
#
#  - I/O: o top trata addr[8]=1 como I/O. Como as linhas 12-14 do frame
#    buffer (0x300+) tem esse bit, os sw nelas tambem tocam LEDs/HEX por
#    alguns ciclos, ate o sw s3 final sobrescrever. Nao e visivel.
# =====================================================================

.equ DELAY, 0x30000          # atraso por quadro (aumente p/ fogo mais lento)
.equ IO,    0x1fc            # addr[8]=1, addr[3]=1, addr[2]=1 -> LEDs + HEX

.text	# 0x00000000
.globl _start
_start:
	la   s6, frame_buffer    # s6 = base do frame buffer (0x200)
	addi s1, s6, 280         # s1 = linha 14 (combustivel) = fim da propagacao
	li   s2, IO              # endereco de I/O (LEDs + displays de 7 seg)
	li   s3, 0x2545f491      # estado do xorshift32 (nunca pode ser 0)
	li   s4, 0x01010101      # um bit por byte (pixel)
	li   s5, 0x3f3f3f3f      # 4 pixels brancos

frame:
	mv   s0, s6              # s0 = palavra de destino (linha y)

word:
	lw   t0, 16(s0)          # palavra "anterior" (ver nota de bordas acima)
	lw   t1, 20(s0)          # palavra da linha de baixo, logo abaixo de nos
	lw   t2, 24(s0)          # palavra "seguinte" (ver nota de bordas acima)

	# vizinhos deslocados de 1 pixel (byte)
	slli t3, t1, 8
	srli t5, t0, 24
	or   t3, t3, t5          # t3 = calor vindo de x-1
	srli t4, t1, 8
	slli t5, t2, 24
	or   t4, t4, t5          # t4 = calor vindo de x+1

	# xorshift32: 13, 17, 5
	slli t5, s3, 13
	xor  s3, s3, t5
	srli t5, s3, 17
	xor  s3, s3, t5
	slli t5, s3, 5
	xor  s3, s3, t5

	# mascaras por pixel (0xff onde vale, 0x00 onde nao): (b<<8)-b
	and  t5, s3, s4          # bit 0 de cada byte
	srli t6, s3, 1
	and  t6, t6, s4          # bit 1 de cada byte
	and  a0, t5, t6          # pixels 11: vem da direita (25%)
	xor  a1, t5, a0          # pixels 01: vem da esquerda (25%)
	slli a2, a0, 8
	sub  a0, a2, a0          # a0 = mascara "direita"
	slli a2, a1, 8
	sub  a1, a2, a1          # a1 = mascara "esquerda"

	# escolhe a fonte de cada pixel: t1 = reto | t3 esq | t4 dir
	xor  a2, t1, t3
	and  a2, a2, a1
	xor  t1, t1, a2
	xor  a2, t1, t4
	and  a2, a2, a0
	xor  t1, t1, a2

	# esfria 1 degrau em metade dos pixels
	srli t5, s3, 2
	and  t5, t5, s4
	slli a2, t5, 8
	sub  t5, a2, t5          # t5 = mascara "esfria"
	slli a2, t1, 1
	and  a2, a2, t1          # a2 = todos esfriados
	xor  a2, a2, t1          # a2 = so os bits que mudam
	and  a2, a2, t5
	xor  t1, t1, a2

	sw   t1, 0(s0)           # escreve na linha y
	addi s0, s0, 4
	bne  s0, s1, word        # linhas 0..13 (70 palavras)

	# combustivel: linha 14 sempre branca
	sw   s5, 0(s1)
	sw   s5, 4(s1)
	sw   s5, 8(s1)
	sw   s5, 12(s1)
	sw   s5, 16(s1)

	sw   s3, 0(s2)           # brasas: aleatorio nos LEDs e nos HEX

	li   a0, DELAY
delay:
	addi a0, a0, -1
	bne  a0, x0, delay
	j    frame

.data	# 0x00000200 (ver riscv.ld)
frame_buffer:                # 300 bytes, tudo preto no inicio
	.space 300
	.word 0                  # palavra de guarda: lida so pelo ultimo lw 24(s0) da linha 13
frame_end: