#!/usr/bin/env python3
"""Trilha do Mac Otto: arranjo eletrônico próprio de "Na Gruta do Rei da Montanha" (Edvard Grieg, 1875, domínio público).
Tudo é sintetizado aqui: nenhuma gravação ou amostra de terceiros. Uso: python3 compor.py saida.wav"""
import sys, wave
import numpy as np
from scipy.signal import butter, sosfilt, lfilter, fftconvolve
SR = 48000; BPM = 150; B = 60 / BPM; BAR = 4 * B; DUR = 45.0; N = int(DUR * SR)
rng = np.random.default_rng(7)
hz = lambda m: 440 * 2 ** ((m - 69) / 12)
bus = {k: np.zeros((N, 2)) for k in ('drums', 'bass', 'music', 'send', 'fx')}
def put(b, x, t, g=1.0, pan=0.0, send=0.0):
    i = int(round(t * SR))
    if i >= N: return
    x = x[:N - i]; st = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1) * g * 1.2
    bus[b][i:i + len(x)] += st
    if send: bus['send'][i:i + len(x)] += st * send
def filt(x, f, kind='low', o=2): return sosfilt(butter(o, f, kind, fs=SR, output='sos'), x)
def tt(d): return np.arange(int(d * SR)) / SR
def fade(x, a=.002, r=.01):
    n, m = int(a * SR), int(r * SR); x = x.copy(); x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m); return x

cache = {}
def memo(f):
    def g(*a):
        k = (f.__name__, a)
        if k not in cache: cache[k] = f(*a)
        return cache[k]
    return g
@memo
def pizz(m, d=.55, bright=.5):           # corda pinçada (Karplus-Strong) com corpo de contrabaixo/cello
    f = hz(m); P = SR / f - .5; n = int(P); fr = P - n
    ex = np.zeros(int(d * SR)); e = rng.uniform(-1, 1, n); e = filt(e, min(9000, 700 + f * (4 + 10 * bright)), 'low', 1); ex[:n] = e
    g = .5 ** (1 / (f * (.10 if m > 55 else .16))); a = np.zeros(n + 3); a[0] = 1; w = g * np.array([.5 * (1 - fr), .5, .5 * fr]); a[n:n + 3] = -w
    y = lfilter([1], a, ex); y = y + .5 * filt(y, [110, 260], 'band', 1) + .3 * filt(y, [380, 620], 'band', 1)
    y = y * np.exp(-tt(d)[:len(y)] * 5); return fade(y / np.abs(y).max(), .001, .05)
def saw(f, d, det=0.0, ph=0.0):
    p = (f * (1 + det) * tt(d) + ph) % 1; dt = f / SR; y = 2 * p - 1           # serra com correção de aliasing
    a = p < dt; b = p > 1 - dt; q = p[a] / dt; y[a] -= q + q - q * q - 1; q = (p[b] - 1) / dt; y[b] -= q * q + q + q + 1; return y
def sweep(x, f0, f1, tau, res=.0):       # passa-baixas com envelope, por blocos curtos
    out = np.zeros_like(x); zi = np.zeros((2, 2)); n = 96
    for i in range(0, len(x), n):
        fc = f1 + (f0 - f1) * np.exp(-i / SR / tau); s = butter(4, min(fc, 18000), fs=SR, output='sos'); out[i:i + n], zi = sosfilt(s, x[i:i + n], zi=zi)
    return out
@memo
def bass(m, d):
    f = hz(m); x = sum(saw(f, d, k, p) for k, p in ((-.004, .1), (.004, .6))) * .5 + .5 * np.sign(np.sin(2 * np.pi * f * tt(d))) * .5
    x = sweep(x, 3600, 260, .07); x = np.tanh(x * 2.2) * .7 + .55 * np.sin(2 * np.pi * f * tt(d)) ; return fade(x * np.exp(-tt(d) * 2.2), .002, .02)
@memo
def lead(m, d, br):
    f = hz(m); x = sum(saw(f, d, k, p) for k, p in ((-.009, .0), (-.004, .3), (0, .55), (.005, .8), (.010, .2))) / 3
    x = sweep(x, br, 700, .09); return fade(np.tanh(x * 1.6) * np.exp(-tt(d) * 4.5), .002, .02)
@memo
def stab(ms, d):                         # metais: acorde de serras com ataque aberto
    x = sum(saw(hz(m), d, k, p) for m in ms for k, p in ((-.006, .1), (.006, .7), (0, .4))) / len(ms) / 1.6
    x = sweep(x, 6500, 900, .16); return fade(np.tanh(x * 1.8) * np.exp(-tt(d) * 3.4), .004, .05)
@memo
def kick():
    t = tt(.34); ph = 2 * np.pi * np.cumsum(47 + 190 * np.exp(-t / .022) + 40 * np.exp(-t / .09)) / SR
    x = np.sin(ph) * np.exp(-t * 9) ; x[:240] += filt(rng.normal(size=240), 3000, 'high', 1) * .25 * np.linspace(1, 0, 240); return fade(np.tanh(x * 2.1), .0005, .03)
@memo
def clap():
    t = tt(.3); x = filt(rng.normal(size=len(t)), [900, 7500], 'band'); e = sum(np.where(t >= d, np.exp(-(t - d) * 190), 0) for d in (0, .010, .021)) * .6 + np.where(t >= .028, np.exp(-(t - .028) * 17), 0)
    return fade(x * e / 1.4, .0005, .03) + .35 * np.sin(2 * np.pi * 190 * t) * np.exp(-t * 40)
@memo
def snare():
    t = tt(.2); return fade(filt(rng.normal(size=len(t)), [700, 9500], 'band') * np.exp(-t * 24) + .7 * np.sin(2 * np.pi * (185 + 60 * np.exp(-t * 60)) * t) * np.exp(-t * 28), .0005, .02)
@memo
def hat(d): t = tt(d); return fade(filt(rng.normal(size=len(t)), 7800, 'high', 4) * np.exp(-t * 5.5 / d), .0005, .01)
@memo
def snap():                              # estalo de dedo
    t = tt(.09); return fade(filt(rng.normal(size=len(t)), [1700, 3600], 'band', 2) * np.exp(-t * 85) * 2.2, .0003, .01)
@memo
def boom():
    t = tt(2.2); ph = 2 * np.pi * np.cumsum(34 + 70 * np.exp(-t / .12)) / SR; return fade(np.tanh(np.sin(ph) * 1.6) * np.exp(-t * 1.9) + filt(rng.normal(size=len(t)), 1800, 'low') * np.exp(-t * 5) * .8, .001, .3)
def riser(d): t = tt(d); x = rng.normal(size=len(t)); q = t / d; return fade((filt(x, [1200, 5000], 'band') * q ** 2.2 + filt(x, 6000, 'high') * q ** 4), .01, .004)
def crash(d=2.0): t = tt(d); return fade(filt(rng.normal(size=len(t)), 4200, 'high', 2) * np.exp(-t * 2.6), .001, .2)

# ---------- tema: (colcheia, duração, nota) em si menor, grau 0 = si ----------
Bm = 47; r0 = [0, 2, 3, 5, 7, 3, 7]; r1 = [6, 2, 6]; r2 = [5, 1, 5]
def frase(alto):
    ev = []; o = 7 if alto else 0
    def run(b, ns, last=2): ev.extend([(b * 8 + i, 2 if i == len(ns) - 1 and last == 2 else 1, n) for i, n in enumerate(ns)])
    if not alto:
        run(0, [0, 2, 3, 5, 7, 3, 7]); ev.extend([(8, 1, 6), (9, 1, 2), (10, 2, 6), (12, 1, 5), (13, 1, 1), (14, 2, 5)])
        ev.extend([(16 + i, 1, n) for i, n in enumerate([0, 2, 3, 5, 7, 3, 7, 12])]); ev.extend([(24, 1, 10), (25, 1, 7), (26, 1, 3), (27, 1, 7), (28, 4, 10)])
    else:                                 # resposta uma quinta acima (fá sustenido maior)
        a = [7, 9, 11, 12, 14, 11, 14]
        run(0, a); ev.extend([(8, 1, 15), (9, 1, 11), (10, 2, 15), (12, 1, 14), (13, 1, 11), (14, 2, 14)])
        run(2, a); ev.extend([(24, 1, 15), (25, 1, 11), (26, 2, 15), (28, 4, 14)])
    return ev
E8 = B / 2
def tema(bar0, alto, fn, tr=0):
    for s, d, n in frase(alto): fn(bar0 * BAR + s * E8, d * E8, Bm + n + tr, s)

# A) 0 a 6,4 s: só pinçado grave e estalo, na ponta do pé
def grave(t, d, m, s): put('music', pizz(m - 12 + 12), t, .62 + .1 * (s % 8 == 0), -.12, .25); put('bass', pizz(m - 12, .5, .3), t, .5)
tema(0, False, grave)
for b in range(0, 4):
    for k in (1, 3): put('drums', snap(), (b * 4 + k) * B, .5, .25, .35)
# B) 6,4 a 12,8 s: responde a oitava de cima, entra pulso e a tensão sobe
def medio(t, d, m, s): put('music', pizz(m + 12 - 12, .45, .8), t, .55, -.15, .25); put('music', pizz(m, .4, .9), t, .42, .3, .3); put('bass', pizz(m - 12, .5, .4), t, .45)
tema(4, True, medio)
for b in range(4, 8):
    for k in (1, 3): put('drums', snap(), (b * 4 + k) * B, .55, .25, .3)
    for k in range(8): put('drums', hat(.05), b * BAR + k * E8, .10 + .05 * (b - 4) / 3 + .05 * (k % 2), .2)
    if b < 7: put('drums', kick(), b * BAR, .55); put('drums', kick(), b * BAR + 2 * B, .55)
for i, k in enumerate(np.concatenate([np.arange(0, 2, .5), np.arange(2, 3, .25), np.arange(3, 3.5, .125)])): put('drums', snare(), 7 * BAR + k * B, .16 + .5 * (k / 3.5) ** 1.6, 0, .15)
put('fx', riser(2 * BAR - B / 2), 6 * BAR, .30)

# batida da virada
def groove(b, cheio, fill=False):
    t0 = b * BAR
    for k in range(4):
        if not (fill and k == 3): put('drums', kick(), t0 + k * B, .98)
    for k in (1, 3): put('drums', clap(), t0 + k * B, .80, 0, .14)
    for k in range(8): put('drums', hat(.16 if k % 2 else .04), t0 + k * E8, .46 if k % 2 else .22, .22)
    if cheio:
        for k in range(16): put('drums', hat(.03), t0 + k * B / 4, .19 + .09 * (k % 4 == 2), -.35)
        for k in (2.75, 3.5): put('drums', snare(), t0 + k * B, .22, .2, .1)
    if fill:
        for k in np.arange(3, 4, .25): put('drums', snare(), t0 + k * B, .35 + .3 * (k - 3), 0, .1)
def cheio(oit, br, pz=True):
    def f(t, d, m, s):
        put('bass', bass(m - 12, min(d, E8 * 1.6) * .95), t, .50); put('music', lead(m + 12, min(d, .5), br), t, .34, -.25, .22); put('music', lead(m, min(d, .5), br * .8), t, .26, .25, .12)
        if pz: put('music', pizz(m + 12, .4, 1.), t, .34, .1, .2)
        if oit: put('music', lead(m + 24, min(d, .4), br * 1.2), t, .15, .4, .35)
    return f
AC = {0: (47, 54, 59, 62), 1: (49, 54, 58, 61)}  # si menor e fá sustenido maior
# C) 12,8 a 25,6 s: virada
tema(8, False, cheio(False, 4200)); tema(12, True, cheio(True, 5200))
for b in range(8, 16): groove(b, b >= 12, b in (11, 15))
for b, c in ((8, 0), (10, 0), (12, 1), (14, 1)):
    for k in (0, 1.5): put('music', stab(tuple(x + 12 for x in AC[c]), .5), b * BAR + k * B, .30, 0, .25)
for b in (8, 12): put('fx', boom(), b * BAR, .55); put('fx', crash(), b * BAR, .30, 0, .1)
# D) 25,6 a 28,8 s: apaga tudo. Só três pinçadas, silêncio e subida
for s, n in ((0, 0), (1, 2), (2, 3), (3, 5), (4, 7)): put('music', pizz(Bm + n, .6, .5), 16 * BAR + s * E8, .75, 0, .6)
for s, n in ((0, 6), (2, 6), (4, 5)): put('music', pizz(Bm + n, .6, .5), 17 * BAR + s * E8, .7, 0, .6)
for k in (1, 3): put('drums', snap(), 16 * BAR + k * B, .6, .25, .7)
put('fx', riser(BAR - .05), 17 * BAR, .30)
for k in np.concatenate([np.arange(2, 3, .25), np.arange(3, 4, .125)]): put('drums', snare(), 17 * BAR + k * B, .12 + .5 * ((k - 2) / 2) ** 1.5, 0, .15)
# E) 28,8 a 41,6 s: segunda virada, um tom acima e mais cheia
TR = 2; tema(18, False, cheio(True, 6200), TR); tema(22, True, cheio(True, 7000), TR)
for b in range(18, 26): groove(b, True, b in (21, 25))
for b in range(18, 26):
    c = 0 if b < 22 else 1
    for k in (0, 1.5, 3): put('music', stab(tuple(x + 12 + TR for x in AC[c]), .45), b * BAR + k * B, .27, 0, .22)
for b in (18, 22, 24): put('fx', boom(), b * BAR, .55); put('fx', crash(), b * BAR, .32, 0, .1)
# F) 41,6 s: batida final e a última pinçada
t = 26 * BAR
put('drums', kick(), t, 1); put('fx', boom(), t, .8); put('fx', crash(2.6), t, .34, 0, .2); put('music', stab((49, 56, 61, 64, 68), 1.4), t, .55, 0, .5); put('bass', bass(37, 1.0), t, .6)
put('music', pizz(61, .7, .8), t + 4 * B, .6, 0, .5); put('music', pizz(49, .9, .5), t + 5 * B, .7, 0, .5)

# ---------- mixagem ----------
duck = np.ones(N)                         # tudo abre espaço para o bumbo
for b in list(range(8, 16)) + list(range(18, 27)):
    for k in range(4 if b < 26 else 1):
        i = int((b * BAR + k * B) * SR); n = int(.22 * SR); e = 1 - .62 * (1 - np.linspace(0, 1, n)) ** 1.6; duck[i:i + n] = np.minimum(duck[i:i + n], e[:N - i])
ir = rng.normal(size=(int(1.3 * SR), 2)) * np.exp(-np.arange(int(1.3 * SR)) / SR * 5.2)[:, None]; ir = np.stack([filt(filt(ir[:, c], 6500), 260, 'high') for c in (0, 1)], 1); ir /= np.sqrt((ir ** 2).sum(0))
wet = np.stack([fftconvolve(bus['send'][:, c], ir[:, c])[:N] for c in (0, 1)], 1)
low = np.stack([filt(bus['bass'][:, c], 38, 'high') for c in (0, 1)], 1); mus = np.stack([filt(bus['music'][:, c], 150, 'high') for c in (0, 1)], 1)
intro = np.ones(N); i8 = int(8 * BAR * SR); intro[:i8] = .92; i16, i18 = int(16 * BAR * SR), int(18 * BAR * SR); intro[i16:i18] = 1.0
mix = bus['drums'] * .80 + bus['fx'] * .8 + (low * .60 + mus * 1.25) * (duck * intro)[:, None] + wet * .55 * (duck * intro)[:, None]
ar = np.stack([filt(mix[:, c], 3200, 'high', 1) for c in (0, 1)], 1); mix = mix + ar * .55
mix = np.tanh(mix * 1.0) / np.tanh(1.0)
# limitador simples com antecipação
pk = np.abs(mix).max(1); w = 240; from_ = np.lib.stride_tricks.sliding_window_view(np.pad(pk, (0, w - 1)), w).max(1); g = np.minimum(1, .84 / np.maximum(from_, 1e-6)); g = np.convolve(np.pad(g, (w - 1, 0), 'edge'), np.ones(w) / w, 'valid')
mix *= g[:, None]; end = int(44.6 * SR); mix[end - SR // 2:end] *= np.linspace(1, 0, SR // 2)[:, None]; mix[end:] = 0
stems = sys.argv[1]
with wave.open(stems, 'wb') as f: f.setnchannels(2); f.setsampwidth(3); f.setframerate(SR); f.writeframes((np.clip(mix, -1, 1) * 8388607).astype('<i4').view('u1').reshape(-1, 4)[:, :3].tobytes())
for a, b, n in ((0, 6.4, 'A'), (6.4, 12.8, 'B'), (12.8, 25.6, 'C'), (25.6, 28.8, 'D'), (28.8, 41.6, 'E'), (41.6, 44.6, 'F')):
    s = mix[int(a * SR):int(b * SR)]; print(n, 'rms %.1f dB' % (20 * np.log10(np.sqrt((s ** 2).mean()) + 1e-9)), 'pico %.2f' % np.abs(s).max(), 'graves/médios/agudos', [round(10 * np.log10((np.stack([filt(s[:, 0], *z)]) ** 2).mean() + 1e-12), 1) for z in ((160, 'low'), ([160, 3000], 'band'), (3000, 'high'))])
