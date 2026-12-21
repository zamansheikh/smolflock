// The bindings of llamadart are its own, so this reaches into its sources.
// ignore_for_file: implementation_imports
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:llamadart/src/backends/llama_cpp/bindings.dart' as ggml;

/// llama.cpp's RPC backend: a model split over this device and others, each
/// holding some of its layers ([#24], [#35]).
///
/// llamadart has no RPC built in, so its module comes from
/// `packaging/rpc/build_module.sh`, built from the same llama.cpp version.
/// llamadart puts RPC devices first when it loads a model, once they are
/// registered. Nothing in the app uses this yet: RPC has no password and no
/// encryption, so it only takes workers on this device or the local network.
///
/// [#24]: https://github.com/zamansheikh/smolflock/issues/24
/// [#35]: https://github.com/zamansheikh/smolflock/issues/35
class RpcBackend {
  RpcBackend._(this._addServer);

  final ggml.ggml_backend_reg_t Function(ffi.Pointer<ffi.Char>) _addServer;

  /// The RPC module that is loaded already, or else the one at [path]. A
  /// bare file name, such as `libggml-rpc.so`, is looked for next to
  /// llamadart's libraries, where an Android app has its modules. Null if there
  /// is none.
  static RpcBackend? load(String path) {
    final rpc = 'RPC'.toNativeUtf8();
    // Any call into llamadart's library loads it, so that it can be found.
    ggml.ggml_backend_dev_count();
    final name = (path.contains('/') ? path : _besideGgml(path)).toNativeUtf8();
    final function = 'ggml_backend_rpc_add_server'.toNativeUtf8();
    try {
      var registry = ggml.ggml_backend_reg_by_name(rpc.cast());
      if (registry == ffi.nullptr) {
        registry = ggml.ggml_backend_load(name.cast());
      }
      if (registry == ffi.nullptr) return null;
      final address = ggml.ggml_backend_reg_get_proc_address(
        registry,
        function.cast(),
      );
      if (address == ffi.nullptr) return null;
      return RpcBackend._(
        address
            .cast<
              ffi.NativeFunction<
                ggml.ggml_backend_reg_t Function(ffi.Pointer<ffi.Char>)
              >
            >()
            .asFunction(),
      );
    } finally {
      malloc
        ..free(rpc)
        ..free(name)
        ..free(function);
    }
  }

  /// Adds the worker at [endpoint], `host:port`, as a device for the models
  /// loaded from now on. Throws an [ArgumentError] for an address outside the
  /// local network, and a [StateError] if the worker does not answer.
  void add(String endpoint) {
    checkRpcEndpoint(endpoint);
    final text = endpoint.toNativeUtf8();
    try {
      final server = _addServer(text.cast());
      if (server == ffi.nullptr) {
        throw StateError('No RPC worker answers at $endpoint.');
      }
      ggml.ggml_backend_register(server);
    } finally {
      malloc.free(text);
    }
  }
}

/// [file] in the folder of the loaded ggml library, or [file] alone if it is
/// not found. Only Linux and Android list what a process has loaded.
String _besideGgml(String file) {
  try {
    for (final line in File('/proc/self/maps').readAsLinesSync()) {
      final at = line.indexOf('/');
      if (at < 0 || !line.endsWith('/libggml-base.so')) continue;
      final library = line.substring(at);
      return '${library.substring(0, library.lastIndexOf('/'))}/$file';
    }
  } on FileSystemException {
    // Not Linux or Android.
  }
  return file;
}

/// Throws an [ArgumentError] unless [endpoint] is `host:port` with an address
/// of this device or of a private network. A name is refused too, because it
/// may lead anywhere.
void checkRpcEndpoint(String endpoint) {
  final colon = endpoint.lastIndexOf(':');
  final host = colon < 0 ? '' : endpoint.substring(0, colon);
  final port = int.tryParse(colon < 0 ? '' : endpoint.substring(colon + 1));
  final address = InternetAddress.tryParse(
    host.startsWith('[') && host.endsWith(']')
        ? host.substring(1, host.length - 1)
        : host,
  );
  if (port == null || port < 1 || port > 65535 || address == null) {
    throw ArgumentError.value(endpoint, 'endpoint', 'Not host:port');
  }
  final b = address.rawAddress;
  final private =
      address.isLoopback ||
      address.isLinkLocal ||
      (address.type == InternetAddressType.IPv4 &&
          (b[0] == 10 ||
              (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
              (b[0] == 192 && b[1] == 168))) ||
      (address.type == InternetAddressType.IPv6 && (b[0] & 0xfe) == 0xfc);
  if (!private) {
    throw ArgumentError.value(
      endpoint,
      'endpoint',
      'RPC has no password, so only this device and the local network',
    );
  }
}
