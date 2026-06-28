import csv
import os
import sys
from pathlib import Path

BACKEND_ROOT = Path(__file__).resolve().parents[1]
if str(BACKEND_ROOT) not in sys.path:
    sys.path.insert(0, str(BACKEND_ROOT))

os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings.local")

import django
from PIL import Image, ImageDraw, ImageFont

django.setup()

from apps.fieldwork.models import WorkUnit


VERSION = 3
SIZE = VERSION * 4 + 17
DATA_CODEWORDS = 55
ECC_CODEWORDS = 15
MASK = 0
ALPHANUMERIC_STATUS = {
    WorkUnit.Status.ACTIVE: "ACTIVE",
    WorkUnit.Status.IN_REVIEW: "IN_REVIEW",
    WorkUnit.Status.ARCHIVED: "ARCHIVED",
}


def _append_bits(bits, value, length):
    for shift in range(length - 1, -1, -1):
        bits.append((value >> shift) & 1)


def _gf_multiply(x_value, y_value):
    result = 0
    while y_value:
        if y_value & 1:
            result ^= x_value
        x_value <<= 1
        if x_value & 0x100:
            x_value ^= 0x11D
        y_value >>= 1
    return result


def _rs_divisor(degree):
    result = [0] * (degree - 1) + [1]
    root = 1
    for _ in range(degree):
        for index in range(degree):
            result[index] = _gf_multiply(result[index], root)
            if index + 1 < degree:
                result[index] ^= result[index + 1]
        root = _gf_multiply(root, 2)
    return result


def _rs_remainder(data):
    divisor = _rs_divisor(ECC_CODEWORDS)
    result = [0] * ECC_CODEWORDS
    for byte in data:
        factor = byte ^ result.pop(0)
        result.append(0)
        for index, coefficient in enumerate(divisor):
            result[index] ^= _gf_multiply(coefficient, factor)
    return result


def _encode_payload(payload):
    data = payload.encode("utf-8")
    if len(data) > 53:
        raise ValueError(f"QR payload is too long for version {VERSION}-L: {payload}")

    bits = []
    _append_bits(bits, 0x4, 4)
    _append_bits(bits, len(data), 8)
    for byte in data:
        _append_bits(bits, byte, 8)

    capacity = DATA_CODEWORDS * 8
    _append_bits(bits, 0, min(4, capacity - len(bits)))
    while len(bits) % 8:
        bits.append(0)

    codewords = []
    for index in range(0, len(bits), 8):
        value = 0
        for bit in bits[index : index + 8]:
            value = (value << 1) | bit
        codewords.append(value)

    pad = 0xEC
    while len(codewords) < DATA_CODEWORDS:
        codewords.append(pad)
        pad = 0x11 if pad == 0xEC else 0xEC
    return codewords + _rs_remainder(codewords)


def _empty_matrix():
    return [[False for _ in range(SIZE)] for _ in range(SIZE)], [
        [False for _ in range(SIZE)] for _ in range(SIZE)
    ]


def _set_function(matrix, reserved, x_value, y_value, dark):
    if 0 <= x_value < SIZE and 0 <= y_value < SIZE:
        matrix[y_value][x_value] = dark
        reserved[y_value][x_value] = True


def _draw_finder(matrix, reserved, x_value, y_value):
    for dy in range(-1, 8):
        for dx in range(-1, 8):
            xx = x_value + dx
            yy = y_value + dy
            if not (0 <= xx < SIZE and 0 <= yy < SIZE):
                continue
            dark = (
                0 <= dx <= 6
                and 0 <= dy <= 6
                and (
                    dx in (0, 6)
                    or dy in (0, 6)
                    or (2 <= dx <= 4 and 2 <= dy <= 4)
                )
            )
            _set_function(matrix, reserved, xx, yy, dark)


def _draw_alignment(matrix, reserved, center_x, center_y):
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            distance = max(abs(dx), abs(dy))
            _set_function(matrix, reserved, center_x + dx, center_y + dy, distance != 1)


def _format_bits():
    data = (1 << 3) | MASK
    remainder = data
    for _ in range(10):
        remainder = (remainder << 1) ^ (0x537 if (remainder >> 9) & 1 else 0)
    return ((data << 10) | remainder) ^ 0x5412


def _bit(value, index):
    return ((value >> index) & 1) != 0


def _draw_format_bits(matrix, reserved):
    bits = _format_bits()
    for index in range(6):
        _set_function(matrix, reserved, 8, index, _bit(bits, index))
    _set_function(matrix, reserved, 8, 7, _bit(bits, 6))
    _set_function(matrix, reserved, 8, 8, _bit(bits, 7))
    _set_function(matrix, reserved, 7, 8, _bit(bits, 8))
    for index in range(9, 15):
        _set_function(matrix, reserved, 14 - index, 8, _bit(bits, index))

    for index in range(8):
        _set_function(matrix, reserved, SIZE - 1 - index, 8, _bit(bits, index))
    for index in range(8, 15):
        _set_function(matrix, reserved, 8, SIZE - 15 + index, _bit(bits, index))
    _set_function(matrix, reserved, 8, SIZE - 8, True)


def _draw_function_patterns(matrix, reserved):
    _draw_finder(matrix, reserved, 0, 0)
    _draw_finder(matrix, reserved, SIZE - 7, 0)
    _draw_finder(matrix, reserved, 0, SIZE - 7)

    for index in range(SIZE):
        if not reserved[6][index]:
            _set_function(matrix, reserved, index, 6, index % 2 == 0)
        if not reserved[index][6]:
            _set_function(matrix, reserved, 6, index, index % 2 == 0)

    _draw_alignment(matrix, reserved, 22, 22)
    _draw_format_bits(matrix, reserved)


def _make_matrix(payload):
    codewords = _encode_payload(payload)
    bit_stream = []
    for byte in codewords:
        _append_bits(bit_stream, byte, 8)

    matrix, reserved = _empty_matrix()
    _draw_function_patterns(matrix, reserved)

    bit_index = 0
    upward = True
    right = SIZE - 1
    while right >= 1:
        if right == 6:
            right -= 1
        for vertical in range(SIZE):
            y_value = SIZE - 1 - vertical if upward else vertical
            for x_value in (right, right - 1):
                if reserved[y_value][x_value]:
                    continue
                dark = bit_stream[bit_index] == 1 if bit_index < len(bit_stream) else False
                if (x_value + y_value) % 2 == 0:
                    dark = not dark
                matrix[y_value][x_value] = dark
                bit_index += 1
        upward = not upward
        right -= 2

    _draw_format_bits(matrix, reserved)
    return matrix


def _qr_image(payload, scale=14, border=4):
    matrix = _make_matrix(payload)
    pixel_size = (SIZE + border * 2) * scale
    image = Image.new("RGB", (pixel_size, pixel_size), "white")
    draw = ImageDraw.Draw(image)
    for y_value, row in enumerate(matrix):
        for x_value, dark in enumerate(row):
            if dark:
                left = (x_value + border) * scale
                top = (y_value + border) * scale
                draw.rectangle(
                    (left, top, left + scale - 1, top + scale - 1),
                    fill="black",
                )
    return image


def _font(size, bold=False):
    candidates = (
        "C:/Windows/Fonts/segoeuib.ttf" if bold else "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/arialbd.ttf" if bold else "C:/Windows/Fonts/arial.ttf",
    )
    for candidate in candidates:
        try:
            return ImageFont.truetype(candidate, size)
        except OSError:
            continue
    return ImageFont.load_default()


def _draw_centered(draw, bounds, text, font, fill="black"):
    left, top, right, bottom = bounds
    box = draw.textbbox((0, 0), text, font=font)
    width = box[2] - box[0]
    height = box[3] - box[1]
    draw.text(
        (left + (right - left - width) / 2, top + (bottom - top - height) / 2),
        text,
        fill=fill,
        font=font,
    )


def _card(unit):
    card = Image.new("RGB", (720, 940), "white")
    draw = ImageDraw.Draw(card)
    title_font = _font(34, bold=True)
    body_font = _font(24)
    qr_font = _font(20)

    draw.rectangle((0, 0, 719, 939), outline=(32, 32, 32), width=3)
    _draw_centered(draw, (24, 24, 696, 78), unit.unit_code, title_font)
    _draw_centered(draw, (24, 80, 696, 122), unit.title[:58], body_font)

    status = ALPHANUMERIC_STATUS.get(unit.status, unit.status)
    _draw_centered(draw, (24, 126, 696, 164), status, body_font)

    qr = _qr_image(unit.qr_value)
    qr_left = (card.width - qr.width) // 2
    card.paste(qr, (qr_left, 182))
    _draw_centered(draw, (24, 760, 696, 814), unit.qr_value, qr_font)
    _draw_centered(draw, (24, 824, 696, 884), "Gordion North Unit QR", body_font)
    return card


def _sheet(cards, columns=2):
    gap = 28
    rows = (len(cards) + columns - 1) // columns
    width = columns * 720 + (columns + 1) * gap
    height = rows * 940 + (rows + 1) * gap
    sheet = Image.new("RGB", (width, height), (245, 245, 242))
    for index, card in enumerate(cards):
        col = index % columns
        row = index // columns
        x_value = gap + col * (720 + gap)
        y_value = gap + row * (940 + gap)
        sheet.paste(card, (x_value, y_value))
    return sheet


def main():
    output_dir = BACKEND_ROOT.parent / "outputs" / "gordion_north_unit_qr"
    output_dir.mkdir(parents=True, exist_ok=True)

    units = list(
        WorkUnit.objects.filter(site__site_code="GORDION-2026-NORTH").order_by("unit_code")
    )
    rows = []
    cards = []
    active_cards = []
    for unit in units:
        card = _card(unit)
        status = ALPHANUMERIC_STATUS.get(unit.status, unit.status)
        filename = f"{unit.unit_code}_{status}.png"
        card.save(output_dir / filename)
        cards.append(card)
        if unit.status == WorkUnit.Status.ACTIVE:
            active_cards.append(card)
        rows.append(
            {
                "unit_code": unit.unit_code,
                "title": unit.title,
                "status": unit.status,
                "qr_value": unit.qr_value,
                "file": filename,
            }
        )

    active_sheet = _sheet(active_cards)
    all_sheet = _sheet(cards)
    active_sheet.save(output_dir / "gordion_north_active_unit_qr_codes.png")
    all_sheet.save(output_dir / "gordion_north_all_unit_qr_codes.png")
    active_sheet.save(output_dir / "gordion_north_active_unit_qr_codes.pdf", "PDF")
    all_sheet.save(output_dir / "gordion_north_all_unit_qr_codes.pdf", "PDF")

    with (output_dir / "manifest.csv").open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(
            handle,
            fieldnames=("unit_code", "title", "status", "qr_value", "file"),
        )
        writer.writeheader()
        writer.writerows(rows)

    print(f"Wrote {len(rows)} Gordion unit QR cards to {output_dir}")
    for row in rows:
        print(f"{row['unit_code']},{row['status']},{row['qr_value']}")


if __name__ == "__main__":
    main()
