import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:smolflock/smolflock.dart';

/// A model the app can download.
///
/// The address names an exact revision and the file is checked against
/// [sha256], so what runs is what was tested.
class PhoneModel {
  const PhoneModel({
    required this.id,
    required this.name,
    required this.advice,
    required this.bytes,
    required this.sha256,
    required this.url,
    required this.license,
    this.expert,
  });

  PhoneModel.of(Expert expert)
    : this(
        id: expert.name,
        name: expert.title,
        advice: expert.description,
        bytes: expert.model!.bytes,
        sha256: expert.model!.sha256,
        url: expert.model!.url,
        license: expert.model!.license,
        expert: expert,
      );

  final String id;
  final String name;

  /// What it is for, and which devices it suits.
  final String advice;
  final int bytes;
  final String sha256;
  final String url;
  final String license;

  /// What it is good at and how to ask it.
  final Expert? expert;

  /// Whether one can chat with it.
  bool get isGeneral => areGeneral([?expert]);

  String get size => bytes >= 1000000000
      ? '${(bytes / 1e9).toStringAsFixed(1)} GB'
      : '${(bytes / 1e6).round()} MB';
}

/// The models that come with the app: those for everything first, and then the
/// experts for one thing. Each is described in an `expert.yaml`.
Future<List<PhoneModel>> loadModels() async {
  final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
  return sortedModels([
    for (final asset in assets.listAssets())
      if (asset.startsWith('packages/smolflock/experts/'))
        Expert.parse(await rootBundle.loadString(asset)),
  ]);
}

List<PhoneModel> sortedModels(Iterable<Expert> experts) =>
    [
      for (final expert in experts)
        if (expert.model != null) PhoneModel.of(expert),
    ]..sort((a, b) {
      if (a.isGeneral != b.isGeneral) return a.isGeneral ? -1 : 1;
      return a.bytes.compareTo(b.bytes);
    });

/// A download that stopped, with a message for the user.
class DownloadException implements Exception {
  DownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Keeps model files on this device.
class ModelStore {
  ModelStore(this.folder, {this.models = const []});

  final Directory folder;

  /// What can be downloaded.
  final List<PhoneModel> models;

  File file(PhoneModel model) => File(p.join(folder.path, '${model.id}.gguf'));
  File _part(PhoneModel model) => File('${file(model).path}.part');

  bool has(PhoneModel model) => file(model).existsSync();

  Future<void> delete(PhoneModel model) async {
    for (final f in [file(model), _part(model)]) {
      if (f.existsSync()) await f.delete();
    }
  }

  /// Downloads [model] and yields progress from 0 to 1. Cancelling the
  /// subscription pauses: the next call continues where this one stopped.
  Stream<double> download(PhoneModel model) async* {
    await folder.create(recursive: true);
    final part = _part(model);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    IOSink? sink;
    try {
      var have = part.existsSync() ? part.lengthSync() : 0;
      if (have > model.bytes) {
        await part.delete();
        have = 0;
      }
      if (have < model.bytes) {
        final request = await client.getUrl(Uri.parse(model.url));
        if (have > 0) {
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
        }
        final response = await request.close();
        switch (response.statusCode) {
          case HttpStatus.partialContent:
            break;
          case HttpStatus.ok:
            have = 0; // The server ignored the range: start again.
          default:
            throw DownloadException(
              'The download server answered ${response.statusCode}. '
              'Please try again later.',
            );
        }
        sink = part.openWrite(
          mode: have == 0 ? FileMode.write : FileMode.append,
        );
        var shown = 0.0;
        await for (final data in response.timeout(
          const Duration(seconds: 30),
        )) {
          sink.add(data);
          have += data.length;
          if (have > model.bytes) break;
          final progress = have / model.bytes;
          if (progress - shown >= 0.002) {
            // Also keeps a fast network from outrunning slow storage.
            await sink.flush();
            yield shown = progress;
          }
        }
        await sink.close();
        sink = null;
        if (have < model.bytes) {
          throw DownloadException(
            'The connection was lost. Tap to continue the download.',
          );
        }
      }
      final digest = await sha256.bind(part.openRead()).first;
      if ('$digest' != model.sha256) {
        await part.delete();
        throw DownloadException(
          'The file was damaged on the way and has been removed. '
          'Please download it again.',
        );
      }
      await part.rename(file(model).path);
      yield 1;
    } on TimeoutException {
      throw DownloadException(
        'The connection is too slow or was lost. Tap to continue.',
      );
    } on FileSystemException catch (e) {
      throw DownloadException(
        e.osError?.errorCode == 28
            ? 'There is not enough free space for this model.'
            : 'The model could not be saved: ${e.message}',
      );
    } on IOException {
      throw DownloadException(
        'No connection to the download server. Tap to continue.',
      );
    } finally {
      await sink?.close();
      client.close(force: true);
    }
  }
}
