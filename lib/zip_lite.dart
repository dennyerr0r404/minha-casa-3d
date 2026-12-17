import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// ZIP simples usado no backup. Grava sem compressão (fotos já são
/// comprimidas) e lê arquivos sem compressão ou com "deflate".
/// Limites: até 65.535 arquivos e 4 GB no total.

class ZipLiteException implements Exception {
  const ZipLiteException(this.message);
  final String message;
  @override
  String toString() => message;
}

final Uint32List _crcTable = () {
  final t = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1);
    }
    t[n] = c;
  }
  return t;
}();

/// CRC-32 (o mesmo do ZIP).
int crc32(List<int> data, [int crc = 0]) {
  var c = crc ^ 0xFFFFFFFF;
  for (final b in data) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

(int, int) _dosDateTime(DateTime d) {
  final year = math.max(1980, math.min(2107, d.year));
  final time = (d.hour << 11) | (d.minute << 5) | (d.second ~/ 2);
  final date = ((year - 1980) << 9) | (d.month << 5) | d.day;
  return (time, date);
}

class _Entry {
  _Entry(this.name, this.crc, this.size, this.offset, this.time, this.date);
  final List<int> name;
  final int crc;
  final int size;
  final int offset;
  final int time;
  final int date;
}

/// Grava um ZIP arquivo por arquivo, sem carregar tudo na memória.
class ZipLiteWriter {
  ZipLiteWriter._(this._raf);

  final RandomAccessFile _raf;
  final List<_Entry> _entries = [];
  int _offset = 0;

  static Future<ZipLiteWriter> create(String path) async =>
      ZipLiteWriter._(await File(path).open(mode: FileMode.write));

  Future<void> addBytes(String name, List<int> data, {DateTime? modified}) async {
    if (_entries.length >= 0xFFFF) {
      throw const ZipLiteException('Arquivos demais para um backup.');
    }
    final nameBytes = utf8.encode(name);
    final size = data.length;
    if (_offset + 30 + nameBytes.length + size > 0xFFFFFFFF) {
      throw const ZipLiteException('O backup passou de 4 GB.');
    }
    final crc = crc32(data);
    final (time, date) = _dosDateTime(modified ?? DateTime.now());

    final h = ByteData(30);
    h.setUint32(0, 0x04034b50, Endian.little);
    h.setUint16(4, 20, Endian.little);
    h.setUint16(6, 0x0800, Endian.little); // nomes em UTF-8
    h.setUint16(8, 0, Endian.little); // sem compressão
    h.setUint16(10, time, Endian.little);
    h.setUint16(12, date, Endian.little);
    h.setUint32(14, crc, Endian.little);
    h.setUint32(18, size, Endian.little);
    h.setUint32(22, size, Endian.little);
    h.setUint16(26, nameBytes.length, Endian.little);
    h.setUint16(28, 0, Endian.little);

    await _raf.writeFrom(h.buffer.asUint8List());
    await _raf.writeFrom(nameBytes);
    await _raf.writeFrom(data);
    _entries.add(_Entry(nameBytes, crc, size, _offset, time, date));
    _offset += 30 + nameBytes.length + size;
  }

  Future<void> addFile(String name, File file) async =>
      addBytes(name, await file.readAsBytes(),
          modified: await file.lastModified());

  Future<void> close() async {
    final cdStart = _offset;
    var cdSize = 0;
    for (final e in _entries) {
      final c = ByteData(46);
      c.setUint32(0, 0x02014b50, Endian.little);
      c.setUint16(4, 20, Endian.little);
      c.setUint16(6, 20, Endian.little);
      c.setUint16(8, 0x0800, Endian.little);
      c.setUint16(10, 0, Endian.little);
      c.setUint16(12, e.time, Endian.little);
      c.setUint16(14, e.date, Endian.little);
      c.setUint32(16, e.crc, Endian.little);
      c.setUint32(20, e.size, Endian.little);
      c.setUint32(24, e.size, Endian.little);
      c.setUint16(28, e.name.length, Endian.little);
      c.setUint16(30, 0, Endian.little);
      c.setUint16(32, 0, Endian.little);
      c.setUint16(34, 0, Endian.little);
      c.setUint16(36, 0, Endian.little);
      c.setUint32(38, 0, Endian.little);
      c.setUint32(42, e.offset, Endian.little);
      await _raf.writeFrom(c.buffer.asUint8List());
      await _raf.writeFrom(e.name);
      cdSize += 46 + e.name.length;
    }
    final end = ByteData(22);
    end.setUint32(0, 0x06054b50, Endian.little);
    end.setUint16(4, 0, Endian.little);
    end.setUint16(6, 0, Endian.little);
    end.setUint16(8, _entries.length, Endian.little);
    end.setUint16(10, _entries.length, Endian.little);
    end.setUint32(12, cdSize, Endian.little);
    end.setUint32(16, cdStart, Endian.little);
    end.setUint16(20, 0, Endian.little);
    await _raf.writeFrom(end.buffer.asUint8List());
    await _raf.flush();
    await _raf.close();
  }
}

/// Arquivo dentro do ZIP.
class ZipLiteEntry {
  const ZipLiteEntry(this.name, this.method, this.compressedSize, this.size,
      this.crc, this.localHeaderOffset);
  final String name;
  final int method;
  final int compressedSize;
  final int size;
  final int crc;
  final int localHeaderOffset;

  bool get isDirectory => name.endsWith('/');
}

/// Lê um ZIP: lista os arquivos e extrai um de cada vez.
class ZipLiteReader {
  ZipLiteReader._(this._raf, this.entries);

  final RandomAccessFile _raf;
  final List<ZipLiteEntry> entries;

  static Future<ZipLiteReader> open(String path) async {
    final raf = await File(path).open();
    try {
      final len = await raf.length();
      if (len < 22) {
        throw const ZipLiteException('Arquivo pequeno demais para ser um backup.');
      }
      final tailLen = math.min(len, 22 + 0xFFFF);
      await raf.setPosition(len - tailLen);
      final tail = await raf.read(tailLen);
      final t = ByteData.sublistView(tail);
      var eocd = -1;
      for (var i = tail.length - 22; i >= 0; i--) {
        if (t.getUint32(i, Endian.little) == 0x06054b50) {
          eocd = i;
          break;
        }
      }
      if (eocd < 0) {
        throw const ZipLiteException('O arquivo não é um ZIP válido.');
      }
      final count = t.getUint16(eocd + 10, Endian.little);
      final cdSize = t.getUint32(eocd + 12, Endian.little);
      final cdOffset = t.getUint32(eocd + 16, Endian.little);
      if (cdOffset + cdSize > len) {
        throw const ZipLiteException('O ZIP está incompleto ou corrompido.');
      }
      await raf.setPosition(cdOffset);
      final cd = await raf.read(cdSize);
      final c = ByteData.sublistView(cd);
      final entries = <ZipLiteEntry>[];
      var p = 0;
      for (var i = 0; i < count; i++) {
        if (p + 46 > cd.length || c.getUint32(p, Endian.little) != 0x02014b50) {
          throw const ZipLiteException('O índice do ZIP está corrompido.');
        }
        final flags = c.getUint16(p + 8, Endian.little);
        final method = c.getUint16(p + 10, Endian.little);
        final crc = c.getUint32(p + 16, Endian.little);
        final csize = c.getUint32(p + 20, Endian.little);
        final usize = c.getUint32(p + 24, Endian.little);
        final nlen = c.getUint16(p + 28, Endian.little);
        final xlen = c.getUint16(p + 30, Endian.little);
        final klen = c.getUint16(p + 32, Endian.little);
        final offset = c.getUint32(p + 42, Endian.little);
        if (p + 46 + nlen > cd.length) {
          throw const ZipLiteException('O índice do ZIP está corrompido.');
        }
        final nameBytes = cd.sublist(p + 46, p + 46 + nlen);
        final name = (flags & 0x0800) != 0
            ? utf8.decode(nameBytes, allowMalformed: true)
            : latin1.decode(nameBytes);
        entries.add(ZipLiteEntry(name, method, csize, usize, crc, offset));
        p += 46 + nlen + xlen + klen;
      }
      return ZipLiteReader._(raf, entries);
    } catch (e) {
      await raf.close();
      rethrow;
    }
  }

  ZipLiteEntry? find(String name) {
    for (final e in entries) {
      if (e.name == name) return e;
    }
    return null;
  }

  /// Conteúdo de um arquivo, conferido pelo CRC.
  Future<Uint8List> read(ZipLiteEntry e) async {
    await _raf.setPosition(e.localHeaderOffset);
    final h = await _raf.read(30);
    if (h.length < 30) {
      throw const ZipLiteException('O ZIP está incompleto.');
    }
    final b = ByteData.sublistView(h);
    if (b.getUint32(0, Endian.little) != 0x04034b50) {
      throw const ZipLiteException('O ZIP está corrompido.');
    }
    final start = e.localHeaderOffset +
        30 +
        b.getUint16(26, Endian.little) +
        b.getUint16(28, Endian.little);
    await _raf.setPosition(start);
    final raw = await _raf.read(e.compressedSize);
    if (raw.length != e.compressedSize) {
      throw ZipLiteException('O arquivo ${e.name} está incompleto no ZIP.');
    }
    final Uint8List data;
    if (e.method == 0) {
      data = raw;
    } else if (e.method == 8) {
      data = Uint8List.fromList(ZLibCodec(raw: true).decode(raw));
    } else {
      throw ZipLiteException('Compressão não suportada em ${e.name}.');
    }
    if (crc32(data) != e.crc) {
      throw ZipLiteException('O arquivo ${e.name} está corrompido no ZIP.');
    }
    return data;
  }

  Future<void> close() => _raf.close();
}
