#!/usr/bin/env python3
"""Обрезает хвост MP3-реплики (по умолчанию — последние 4 секунды у vo_escanor_bless.mp3).

Режет по кадрам MPEG (без перекодирования): файл остаётся валидным MP3.
Если в начале есть служебный кадр Xing/Info (таблица для быстрого перехода),
он удаляется, чтобы длительность считалась по реальным кадрам.

Запуск:
    python tools/trim_voice.py                       # обрезать vo_escanor_bless на 4 с
    python tools/trim_voice.py --file X.mp3 --cut 4  # свой файл и своя обрезка
"""
import argparse
import os
import struct

BITRATES = [None, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, None]
SAMPLERATES = [44100, 48000, 32000]


def id3v2_size(data):
    """Размер ID3v2-тега в начале файла (0, если тега нет)."""
    if data[:3] != b"ID3":
        return 0
    size = (data[6] << 21) | (data[7] << 14) | (data[8] << 7) | data[9]
    return 10 + size


def parse_frames(data, start):
    """Возвращает список (offset, length, duration) кадров MPEG-аудио."""
    frames = []
    i = start
    n = len(data)
    while i + 4 <= n:
        if data[i] != 0xFF or (data[i + 1] & 0xE0) != 0xE0:
            i += 1
            continue
        ver = (data[i + 1] >> 3) & 3
        layer = (data[i + 1] >> 1) & 3
        br_idx = (data[i + 2] >> 4) & 15
        sr_idx = (data[i + 2] >> 2) & 3
        pad = (data[i + 2] >> 1) & 1
        if layer != 1 or br_idx in (0, 15) or sr_idx == 3 or ver == 1:
            i += 1
            continue
        if ver == 3:
            sr = SAMPLERATES[sr_idx]
            spf = 1152
        elif ver == 2:
            sr = SAMPLERATES[sr_idx] // 2
            spf = 1152
        else:
            sr = SAMPLERATES[sr_idx] // 4
            spf = 1152
        br = BITRATES[br_idx] * 1000
        flen = int(spf / 8 * br / sr) + pad
        if flen <= 4:
            i += 1
            continue
        frames.append((i, flen, spf / float(sr)))
        i += flen
    return frames


def main():
    ap = argparse.ArgumentParser()
    here = os.path.dirname(os.path.abspath(__file__))
    default = os.path.join(here, "..", "assets", "audio", "vo_escanor_bless.mp3")
    ap.add_argument("--file", default=default, help="путь к mp3")
    ap.add_argument("--cut", type=float, default=4.0, help="сколько секунд отрезать с конца")
    args = ap.parse_args()
    path = os.path.abspath(args.file)
    data = open(path, "rb").read()
    print("file:", path, "size:", len(data))
    # ID3v1 в конце
    if data[-128:-125] == b"TAG":
        data = data[:-128]
    head = id3v2_size(data)
    frames = parse_frames(data, head)
    total = sum(f[2] for f in frames)
    print("frames: %d, duration: %.2f s" % (len(frames), total))
    # служебный кадр Xing/Info в начале — убираем
    first = frames[0]
    if data[first[0]:first[0] + first[1]].find(b"Xing") >= 0 or \
            data[first[0]:first[0] + first[1]].find(b"Info") >= 0:
        print("dropping Xing/Info header frame")
        frames = frames[1:]
    # отрезаем с конца
    cut = args.cut
    keep = []
    acc = 0.0
    for f in frames:
        acc += f[2]
        keep.append(f)
    while keep and acc > total - cut:
        acc -= keep[-1][2]
        keep.pop()
    end_off = keep[-1][0] + keep[-1][1]
    out = data[:end_off]
    open(path, "wb").write(out)
    print("new: frames=%d duration=%.2f s size=%d" % (len(keep), acc, len(out)))


if __name__ == "__main__":
    main()
