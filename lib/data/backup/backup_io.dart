import 'dart:io';

import 'package:flutter/services.dart';

import 'backup_format.dart';

/// A local file as a [ByteSink] (restore staging, database snapshot).
class FileByteSink implements ByteSink {
  FileByteSink(File file) : _sink = file.openWrite();

  final IOSink _sink;
  int _unflushed = 0;

  @override
  Future<void> add(Uint8List bytes) async {
    _sink.add(bytes);
    _unflushed += bytes.length;
    if (_unflushed >= 8 << 20) {
      await _sink.flush();
      _unflushed = 0;
    }
  }

  @override
  Future<void> close() async {
    await _sink.flush();
    await _sink.close();
  }
}

/// A local file as a [ByteSource].
class FileByteSource implements ByteSource {
  FileByteSource(this._file);

  final RandomAccessFile _file;

  static Future<FileByteSource> open(File file) async =>
      FileByteSource(await file.open());

  @override
  Future<Uint8List> read(int maxBytes) => _file.read(maxBytes);

  @override
  Future<void> close() => _file.close();
}

/// A file the user picked with the Android Storage Access Framework.
class PickedDocument {
  const PickedDocument({required this.uri, this.name, this.size});

  final String uri;
  final String? name;
  final int? size;
}

/// Backup documents through the Storage Access Framework (spec 020): the user
/// chooses where a backup is saved and which backup is restored; bytes stream
/// through a platform channel without temporary copies.
/// Native side: `MainActivity.kt`.
class BackupDocuments {
  static const _channel = MethodChannel('moments/backup_documents');

  /// Lets the user choose where to save a new file; null when cancelled.
  static Future<String?> create(String suggestedName) =>
      _channel.invokeMethod<String>('create', {'name': suggestedName});

  /// Lets the user pick an existing file; null when cancelled.
  static Future<PickedDocument?> pick() async {
    final uri = await _channel.invokeMethod<String>('open');
    if (uri == null) return null;
    final info = await _channel.invokeMapMethod<String, Object?>('info', {
      'uri': uri,
    });
    return PickedDocument(
      uri: uri,
      name: info?['name'] as String?,
      size: info?['size'] as int?,
    );
  }

  static Future<ByteSink> openWrite(String uri) async {
    final handle = await _channel.invokeMethod<int>('openWrite', {'uri': uri});
    return _DocumentSink(handle!);
  }

  static Future<ByteSource> openRead(String uri) async {
    final handle = await _channel.invokeMethod<int>('openRead', {'uri': uri});
    return _DocumentSource(handle!);
  }

  /// Removes a document (an unfinished backup); false if it could not.
  static Future<bool> delete(String uri) async =>
      await _channel.invokeMethod<bool>('delete', {'uri': uri}) ?? false;

  /// Free space where the app keeps its data.
  static Future<int> freeBytes() async =>
      await _channel.invokeMethod<int>('freeBytes') ?? 0;
}

class _DocumentSink implements ByteSink {
  _DocumentSink(this._handle);

  final int _handle;

  @override
  Future<void> add(Uint8List bytes) => BackupDocuments._channel
      .invokeMethod<void>('write', {'handle': _handle, 'bytes': bytes});

  @override
  Future<void> close() => BackupDocuments._channel.invokeMethod<void>(
    'closeWrite',
    {'handle': _handle},
  );
}

class _DocumentSource implements ByteSource {
  _DocumentSource(this._handle);

  final int _handle;

  @override
  Future<Uint8List> read(int maxBytes) async =>
      await BackupDocuments._channel.invokeMethod<Uint8List>('read', {
        'handle': _handle,
        'max': maxBytes,
      }) ??
      Uint8List(0);

  @override
  Future<void> close() => BackupDocuments._channel.invokeMethod<void>(
    'closeRead',
    {'handle': _handle},
  );
}
