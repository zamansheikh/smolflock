import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

/// An update that did not work, with a message for the user.
class UpdateException implements Exception {
  UpdateException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// A version of the app, as it is announced in a signed file next to its
/// downloads.
///
/// Nothing is trusted because of where it comes from. The announcement is signed
/// with a key that is not on any server, and it holds the checksum of each
/// download. Whoever controls the download page can therefore hide an update,
/// but not slip in a program of their own.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.files,
    this.news = const [],
  });

  final String version;

  /// What is new, one line each.
  final List<String> news;

  /// The downloads by system, such as `windows` or `linux-arm64`.
  final Map<String, ReleaseFile> files;

  /// Where the announcement of the newest version is.
  static const usualPage = String.fromEnvironment(
    'SMOLFLOCK_UPDATE_URL',
    defaultValue:
        'https://github.com/zamansheikh/smolflock/releases/latest/download/'
        'update.json',
  );

  /// The Ed25519 key that every release is signed with.
  static const usualKey = String.fromEnvironment(
    'SMOLFLOCK_UPDATE_KEY',
    defaultValue: 'CSFzmu19gssuzw3JJ+8Y3knUOfiplXoKBbMJkWjymE0=',
  );

  // The same key also signs whole files for Sparkle on the Mac, so a signature
  // of one kind must never fit the other.
  static const _purpose = 'smolflock update 1\n';
  static const _maxBytes = 64 * 1024;

  /// The newest version, or null if none has been announced. Throws
  /// [UpdateException] if it cannot be read or is not genuine.
  static Future<AppRelease?> latest({
    String page = usualPage,
    String key = usualKey,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..userAgent = 'SmolFlock';
    try {
      final request = await client.getUrl(Uri.parse(page));
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.statusCode == HttpStatus.notFound) return null;
      if (response.statusCode != HttpStatus.ok) {
        throw UpdateException(
          'The download page answered ${response.statusCode}.',
        );
      }
      final bytes = <int>[];
      await for (final data in response.timeout(const Duration(seconds: 20))) {
        bytes.addAll(data);
        if (bytes.length > _maxBytes) throw const FormatException();
      }
      return await open(utf8.decode(bytes), key: key);
    } on FormatException {
      throw UpdateException('The announcement of the new version is damaged.');
    } on UpdateException {
      rethrow;
    } on Exception {
      throw UpdateException('The download page cannot be reached.');
    } finally {
      client.close(force: true);
    }
  }

  /// Reads what [seal] wrote. Throws a [FormatException] if [key] did not sign
  /// it.
  static Future<AppRelease> open(String text, {String key = usualKey}) async {
    if (jsonDecode(text) case {
      'release': final String release,
      'signature': final String signature,
    }) {
      final isGenuine = await Ed25519().verify(
        utf8.encode('$_purpose$release'),
        signature: Signature(
          base64.decode(signature),
          publicKey: SimplePublicKey(
            base64.decode(key),
            type: KeyPairType.ed25519,
          ),
        ),
      );
      if (!isGenuine) throw const FormatException('Wrong signature');
      if (jsonDecode(release) case {
        'version': final String version,
        'news': final List<Object?> news,
        'files': final Map<String, Object?> files,
      }) {
        return AppRelease(
          version: version,
          news: [...news.whereType<String>()],
          files: {
            for (final MapEntry(:key, :value) in files.entries)
              if (value case {
                'url': final String url,
                'bytes': final int bytes,
                'sha256': final String sha256,
              })
                key: ReleaseFile(url: url, bytes: bytes, sha256: sha256),
          },
        );
      }
    }
    throw const FormatException('Not an announcement');
  }

  /// The signed announcement of this version.
  Future<String> seal(KeyPair key) async {
    final release = jsonEncode({
      'version': version,
      'news': news,
      'files': {
        for (final MapEntry(:key, :value) in files.entries)
          key: {'url': value.url, 'bytes': value.bytes, 'sha256': value.sha256},
      },
    });
    final signature = await Ed25519().sign(
      utf8.encode('$_purpose$release'),
      keyPair: key,
    );
    return jsonEncode({
      'release': release,
      'signature': base64.encode(signature.bytes),
    });
  }

  /// Whether this version comes after [other], such as 0.10.0 after 0.9.1.
  bool isNewerThan(String other) {
    List<int> parts(String v) => [
      for (final part in v.split('.')) int.tryParse(part) ?? 0,
    ];
    final (a, b) = (parts(version), parts(other));
    for (var i = 0; i < a.length || i < b.length; i++) {
      final (x, y) = (a.elementAtOrNull(i) ?? 0, b.elementAtOrNull(i) ?? 0);
      if (x != y) return x > y;
    }
    return false;
  }
}

/// A download of a version.
class ReleaseFile {
  const ReleaseFile({
    required this.url,
    required this.bytes,
    required this.sha256,
  });

  final String url;
  final int bytes;

  /// In lower case hexadecimal digits.
  final String sha256;

  /// Downloads to [target] and yields the progress from 0 to 1. When it has
  /// yielded 1, the file is complete and genuine; otherwise there is none.
  Stream<double> download(File target) async* {
    final part = File('${target.path}.part');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..userAgent = 'SmolFlock';
    IOSink? sink;
    try {
      await target.parent.create(recursive: true);
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw UpdateException(
          'The download page answered ${response.statusCode}.',
        );
      }
      sink = part.openWrite();
      final hash = Sha256().newHashSink();
      var have = 0;
      var shown = 0.0;
      await for (final data in response.timeout(const Duration(seconds: 30))) {
        have += data.length;
        if (have > bytes) break;
        sink.add(data);
        hash.add(data);
        final progress = have / bytes;
        if (progress - shown >= 0.01 && progress < 1) {
          // Also keeps a fast network from outrunning slow storage.
          await sink.flush();
          yield shown = progress;
        }
      }
      await sink.close();
      sink = null;
      hash.close();
      final digest = (await hash.hash()).bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      if (have != bytes || digest != sha256) {
        throw UpdateException(
          'The download was damaged on the way. Please try again.',
        );
      }
      await part.rename(target.path);
      yield 1;
    } on FileSystemException catch (e) {
      throw UpdateException(
        e.osError?.errorCode == 28
            ? 'There is not enough free space for the update.'
            : 'The update could not be saved: ${e.message}',
      );
    } on UpdateException {
      rethrow;
    } on Exception {
      throw UpdateException('The connection was lost. Please try again.');
    } finally {
      await sink?.close();
      client.close(force: true);
      if (part.existsSync()) part.deleteSync();
    }
  }
}
