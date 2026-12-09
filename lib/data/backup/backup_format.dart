import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// The moments backup file (spec 020).
///
/// ```text
/// "MOMENTSB" (8 bytes)
/// u32 header length, header JSON (plain: date, counts, KDF + cipher params)
/// chunks: u32 length, u8 last flag, AES-256-GCM ciphertext + 16-byte tag
/// ```
///
/// The plaintext inside the chunks is a list of entries
/// (`u16 name length, name, u64 size, bytes`) ended by a zero name length.
/// Every chunk is authenticated together with the header, its index and the
/// last flag, so a changed, reordered or truncated file is detected.
/// The key is derived from the password with PBKDF2-HMAC-SHA256.

const backupFormatVersion = 1;
const backupFileExtension = 'moments';
const defaultKdfIterations = 300000;
const defaultChunkSize = 1 << 20;
const _magic = [0x4D, 0x4F, 0x4D, 0x45, 0x4E, 0x54, 0x53, 0x42]; // MOMENTSB
const _maxHeaderLength = 64 * 1024;
const _macLength = 16;

/// Where encrypted bytes go (a file, a document picked by the user, memory).
abstract class ByteSink {
  Future<void> add(Uint8List bytes);
  Future<void> close();
}

/// Where encrypted bytes come from; [read] returns at most [maxBytes] bytes
/// and an empty list at the end.
abstract class ByteSource {
  Future<Uint8List> read(int maxBytes);
  Future<void> close();
}

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

class WrongPasswordException implements Exception {
  const WrongPasswordException();

  @override
  String toString() => 'Wrong password.';
}

/// Plain (unencrypted) description of a backup, shown before the password is
/// entered. Holds counts only, no names.
class BackupHeader {
  BackupHeader({
    required this.createdAt,
    required this.appVersion,
    required this.schemaVersion,
    required this.moments,
    required this.items,
    required this.payloadBytes,
    required this.salt,
    required this.noncePrefix,
    this.iterations = defaultKdfIterations,
    this.chunkSize = defaultChunkSize,
    this.format = backupFormatVersion,
  });

  /// New header with a random salt and nonce prefix.
  factory BackupHeader.create({
    required DateTime createdAt,
    required String appVersion,
    required int schemaVersion,
    required int moments,
    required int items,
    required int payloadBytes,
    int iterations = defaultKdfIterations,
    int chunkSize = defaultChunkSize,
  }) {
    final random = Random.secure();
    List<int> bytes(int n) => [for (var i = 0; i < n; i++) random.nextInt(256)];
    return BackupHeader(
      createdAt: createdAt,
      appVersion: appVersion,
      schemaVersion: schemaVersion,
      moments: moments,
      items: items,
      payloadBytes: payloadBytes,
      salt: bytes(16),
      noncePrefix: bytes(4),
      iterations: iterations,
      chunkSize: chunkSize,
    );
  }

  factory BackupHeader.fromJson(Map<String, Object?> j) {
    final kdf = j['kdf'] as Map<String, Object?>;
    final cipher = j['cipher'] as Map<String, Object?>;
    if (kdf['name'] != 'pbkdf2-hmac-sha256' ||
        cipher['name'] != 'aes-256-gcm') {
      throw const BackupFormatException('Unknown backup encryption.');
    }
    final header = BackupHeader(
      format: j['format'] as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(j['created_at'] as int),
      appVersion: j['app_version'] as String,
      schemaVersion: j['schema'] as int,
      moments: j['moments'] as int,
      items: j['items'] as int,
      payloadBytes: j['bytes'] as int,
      iterations: kdf['iterations'] as int,
      salt: base64Decode(kdf['salt'] as String),
      chunkSize: cipher['chunk'] as int,
      noncePrefix: base64Decode(cipher['nonce_prefix'] as String),
    );
    if (header.salt.length < 16 ||
        header.noncePrefix.length != 4 ||
        header.iterations < 1 ||
        header.chunkSize < 1024 ||
        header.chunkSize > 16 << 20) {
      throw const BackupFormatException('This file is not a moments backup.');
    }
    return header;
  }

  final int format;
  final DateTime createdAt;
  final String appVersion;
  final int schemaVersion;
  final int moments;
  final int items;

  /// Size of the backed-up data (database + files), before encryption.
  final int payloadBytes;
  final int iterations;
  final List<int> salt;
  final List<int> noncePrefix;
  final int chunkSize;

  Map<String, Object?> toJson() => {
    'format': format,
    'created_at': createdAt.millisecondsSinceEpoch,
    'app_version': appVersion,
    'schema': schemaVersion,
    'moments': moments,
    'items': items,
    'bytes': payloadBytes,
    'kdf': {
      'name': 'pbkdf2-hmac-sha256',
      'iterations': iterations,
      'salt': base64Encode(salt),
    },
    'cipher': {
      'name': 'aes-256-gcm',
      'chunk': chunkSize,
      'nonce_prefix': base64Encode(noncePrefix),
    },
  };
}

Uint8List _u16(int v) => Uint8List(2)..buffer.asByteData().setUint16(0, v);
Uint8List _u32(int v) => Uint8List(4)..buffer.asByteData().setUint32(0, v);
Uint8List _u64(int v) => Uint8List(8)..buffer.asByteData().setUint64(0, v);
int _readU16(Uint8List b) => ByteData.sublistView(b).getUint16(0);
int _readU32(Uint8List b) => ByteData.sublistView(b).getUint32(0);
int _readU64(Uint8List b) => ByteData.sublistView(b).getUint64(0);

class _ChunkCipher {
  _ChunkCipher(this._key, this._header, this._headerBytes);

  static Future<_ChunkCipher> derive(
    String password,
    BackupHeader header,
    List<int> headerBytes,
  ) async {
    final key = await Pbkdf2.hmacSha256(
      iterations: header.iterations,
      bits: 256,
    ).deriveKeyFromPassword(password: password, nonce: header.salt);
    return _ChunkCipher(key, header, headerBytes);
  }

  final SecretKey _key;
  final BackupHeader _header;
  final List<int> _headerBytes;
  final _aes = AesGcm.with256bits();

  List<int> _nonce(int index) => [..._header.noncePrefix, ..._u64(index)];

  List<int> _aad(int index, bool last) => [
    ..._headerBytes,
    ..._u64(index),
    last ? 1 : 0,
  ];

  Future<Uint8List> encrypt(Uint8List clear, int index, bool last) async {
    final box = await _aes.encrypt(
      clear,
      secretKey: _key,
      nonce: _nonce(index),
      aad: _aad(index, last),
    );
    return (BytesBuilder(copy: false)
          ..add(box.cipherText)
          ..add(box.mac.bytes))
        .takeBytes();
  }

  /// Throws [SecretBoxAuthenticationError] when the key or data is wrong.
  Future<Uint8List> decrypt(Uint8List sealed, int index, bool last) async {
    if (sealed.length < _macLength) {
      throw const BackupFormatException('The backup file is damaged.');
    }
    final split = sealed.length - _macLength;
    final clear = await _aes.decrypt(
      SecretBox(
        Uint8List.sublistView(sealed, 0, split),
        nonce: _nonce(index),
        mac: Mac(Uint8List.sublistView(sealed, split)),
      ),
      secretKey: _key,
      aad: _aad(index, last),
    );
    return clear is Uint8List ? clear : Uint8List.fromList(clear);
  }
}

/// Writes a backup: [start], then [addEntry] for each part, then [finish].
class BackupWriter {
  BackupWriter._(this._sink, this._cipher, int chunkSize)
    : _buffer = Uint8List(chunkSize);

  static Future<BackupWriter> start(
    ByteSink sink,
    BackupHeader header,
    String password,
  ) async {
    final headerBytes = utf8.encode(jsonEncode(header.toJson()));
    await sink.add(
      (BytesBuilder(copy: false)
            ..add(_magic)
            ..add(_u32(headerBytes.length))
            ..add(headerBytes))
          .takeBytes(),
    );
    final cipher = await _ChunkCipher.derive(password, header, headerBytes);
    return BackupWriter._(sink, cipher, header.chunkSize);
  }

  final ByteSink _sink;
  final _ChunkCipher _cipher;
  final Uint8List _buffer;
  int _fill = 0;
  int _index = 0;

  Future<void> _write(List<int> data) async {
    var offset = 0;
    while (offset < data.length) {
      final n = min(_buffer.length - _fill, data.length - offset);
      _buffer.setRange(_fill, _fill + n, data, offset);
      _fill += n;
      offset += n;
      if (_fill == _buffer.length) await _flush(last: false);
    }
  }

  Future<void> _flush({required bool last}) async {
    final clear = Uint8List.fromList(Uint8List.sublistView(_buffer, 0, _fill));
    final sealed = await _cipher.encrypt(clear, _index, last);
    await _sink.add(
      (BytesBuilder(copy: false)
            ..add(_u32(sealed.length))
            ..addByte(last ? 1 : 0)
            ..add(sealed))
          .takeBytes(),
    );
    _index++;
    _fill = 0;
  }

  /// Adds one part. [data] must deliver exactly [size] bytes.
  Future<void> addEntry(String name, int size, Stream<List<int>> data) async {
    final nameBytes = utf8.encode(name);
    if (nameBytes.isEmpty || nameBytes.length > 0xFFFF) {
      throw ArgumentError.value(name, 'name');
    }
    await _write(_u16(nameBytes.length));
    await _write(nameBytes);
    await _write(_u64(size));
    var count = 0;
    await for (final part in data) {
      count += part.length;
      if (count > size) break;
      await _write(part);
    }
    if (count != size) {
      throw StateError('"$name" changed while it was being backed up.');
    }
  }

  Future<void> finish() async {
    await _write(_u16(0));
    await _flush(last: true);
    await _sink.close();
  }
}

/// Reads exactly the requested number of bytes from a [ByteSource].
class _ExactReader {
  _ExactReader(this.source);

  final ByteSource source;
  Uint8List _rest = Uint8List(0);

  Future<Uint8List> read(int n) async {
    final out = BytesBuilder(copy: false);
    var need = n;
    while (need > 0) {
      if (_rest.isEmpty) {
        _rest = await source.read(max(need, 64 * 1024));
        if (_rest.isEmpty) {
          throw const BackupFormatException('The backup file is incomplete.');
        }
      }
      final take = min(need, _rest.length);
      out.add(Uint8List.sublistView(_rest, 0, take));
      _rest = Uint8List.sublistView(_rest, take);
      need -= take;
    }
    return out.takeBytes();
  }

  Future<bool> atEnd() async {
    if (_rest.isNotEmpty) return false;
    _rest = await source.read(1);
    return _rest.isEmpty;
  }
}

/// Reads a backup: [open] (header only), [unlock] with the password, then
/// [readEntries].
class BackupReader {
  BackupReader._(this._in, this.header, this._headerBytes);

  static Future<BackupReader> open(ByteSource source) async {
    final reader = _ExactReader(source);
    final Uint8List magic;
    try {
      magic = await reader.read(_magic.length);
    } on BackupFormatException {
      throw const BackupFormatException('This file is not a moments backup.');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (magic[i] != _magic[i]) {
        throw const BackupFormatException('This file is not a moments backup.');
      }
    }
    final length = _readU32(await reader.read(4));
    if (length == 0 || length > _maxHeaderLength) {
      throw const BackupFormatException('This file is not a moments backup.');
    }
    final headerBytes = await reader.read(length);
    final BackupHeader header;
    try {
      final json = jsonDecode(utf8.decode(headerBytes)) as Map<String, Object?>;
      if ((json['format'] as int) > backupFormatVersion) {
        throw const BackupFormatException(
          'This backup was made by a newer version of moments. Update the app first.',
        );
      }
      header = BackupHeader.fromJson(json);
    } on BackupFormatException {
      rethrow;
    } catch (_) {
      throw const BackupFormatException('This file is not a moments backup.');
    }
    return BackupReader._(reader, header, headerBytes);
  }

  final _ExactReader _in;
  final BackupHeader header;
  final List<int> _headerBytes;
  _ChunkCipher? _cipher;
  Uint8List _plain = Uint8List(0);
  int _index = 0;
  bool _lastSeen = false;

  bool get isUnlocked => _cipher != null;

  /// Derives the key and checks it on the first chunk.
  /// Throws [WrongPasswordException].
  Future<void> unlock(String password) async {
    if (_cipher != null) return;
    final cipher = await _ChunkCipher.derive(password, header, _headerBytes);
    final (sealed, last) = await _readChunk();
    try {
      _plain = await cipher.decrypt(sealed, 0, last);
    } on SecretBoxAuthenticationError {
      _pendingFirst = (sealed, last);
      throw const WrongPasswordException();
    }
    _cipher = cipher;
    _lastSeen = last;
    _index = 1;
  }

  // Kept so another password can be tried without reading the file again.
  (Uint8List, bool)? _pendingFirst;

  Future<(Uint8List, bool)> _readChunk() async {
    final pending = _pendingFirst;
    if (pending != null) {
      _pendingFirst = null;
      return pending;
    }
    final length = _readU32(await _in.read(4));
    final flag = (await _in.read(1))[0];
    if (length > header.chunkSize + _macLength || flag > 1) {
      throw const BackupFormatException('The backup file is damaged.');
    }
    return (await _in.read(length), flag == 1);
  }

  Future<void> _nextChunk() async {
    if (_lastSeen) {
      throw const BackupFormatException('The backup file is damaged.');
    }
    final (sealed, last) = await _readChunk();
    try {
      _plain = await _cipher!.decrypt(sealed, _index, last);
    } on SecretBoxAuthenticationError {
      throw const BackupFormatException('The backup file is damaged.');
    }
    _index++;
    _lastSeen = last;
  }

  Future<Uint8List> _readSome(int maxBytes) async {
    while (_plain.isEmpty) {
      await _nextChunk();
    }
    final take = min(maxBytes, _plain.length);
    final out = Uint8List.sublistView(_plain, 0, take);
    _plain = Uint8List.sublistView(_plain, take);
    return out;
  }

  Future<Uint8List> _readExact(int n) async {
    final out = BytesBuilder(copy: false);
    var need = n;
    while (need > 0) {
      final part = await _readSome(need);
      out.add(part);
      need -= part.length;
    }
    return out.takeBytes();
  }

  /// Calls [open] for every entry; the returned sink receives its bytes
  /// (null skips the entry). Fails with [BackupFormatException] if the file
  /// is damaged or incomplete — check that before trusting any entry.
  Future<void> readEntries(
    Future<ByteSink?> Function(String name, int size) open,
  ) async {
    if (_cipher == null) throw StateError('Call unlock() first.');
    while (true) {
      final nameLength = _readU16(await _readExact(2));
      if (nameLength == 0) break;
      final String name;
      try {
        name = utf8.decode(await _readExact(nameLength));
      } on FormatException {
        throw const BackupFormatException('The backup file is damaged.');
      }
      final size = _readU64(await _readExact(8));
      final sink = await open(name, size);
      var left = size;
      while (left > 0) {
        final part = await _readSome(min(left, 1 << 20));
        left -= part.length;
        if (sink != null) await sink.add(Uint8List.fromList(part));
      }
      await sink?.close();
    }
    if (!_lastSeen || _plain.isNotEmpty || !await _in.atEnd()) {
      throw const BackupFormatException('The backup file is damaged.');
    }
  }

  Future<void> close() => _in.source.close();
}
