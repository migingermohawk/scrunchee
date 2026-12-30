import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../utils/app_logger.dart';

/// Seals and opens a secret with the operating system's own protection.
abstract interface class ProtectionBackend {
  List<int> protect(List<int> data);

  /// Throws when [data] can't be opened (sealed for another user or machine).
  List<int> unprotect(List<int> data);
}

/// Small secrets kept in the settings file, sealed with Windows' own
/// protected storage (DPAPI) for the signed-in Windows user (SEC-06).
///
/// A sealed value starts with `dpapi:v1:`. Elsewhere (Android's app sandbox,
/// Linux) values stay as they were. Older plain values still open, so callers
/// can read them and write them back sealed ([shouldSeal]).
///
/// This keeps the secrets out of the file in readable form, so a copy of the
/// settings file (a backup, another Windows account, a tool that collects
/// files) gives nothing away. A program running as the same Windows user can
/// still ask Windows to open them; that is how DPAPI works.
abstract final class ProtectedText {
  static const String _prefix = 'dpapi:v1:';

  /// Set by tests to stand in for DPAPI.
  @visibleForTesting
  static ProtectionBackend? debugBackend;

  static ProtectionBackend? _windows;

  static ProtectionBackend? get _backend {
    if (debugBackend != null) return debugBackend;
    if (!Platform.isWindows) return null;
    return _windows ??= _Dpapi();
  }

  /// Whether this device seals secrets (Windows).
  static bool get available => _backend != null;

  static bool isSealed(String value) => value.startsWith(_prefix);

  /// Whether [stored] should be written back sealed: it's a plain value on a
  /// device that seals.
  static bool shouldSeal(String stored) => stored.isNotEmpty && !isSealed(stored) && available;

  /// [value] sealed for this Windows user, or [value] unchanged where nothing
  /// seals, or if sealing fails (it is checked by opening it again first).
  static String seal(String value) {
    final backend = _backend;
    if (backend == null || value.isEmpty || isSealed(value)) return value;
    try {
      final clear = utf8.encode(value);
      final sealed = backend.protect(clear);
      final reopened = backend.unprotect(sealed);
      if (!_sameBytes(reopened, clear)) throw StateError('sealed value did not open to the same text');
      return '$_prefix${base64Encode(sealed)}';
    } catch (e) {
      appLogger.w('ProtectedText: could not seal a secret, it stays as it was', error: e);
      return value;
    }
  }

  /// The text in [stored]: opened if sealed, unchanged if plain. Null when a
  /// sealed value can't be opened here (sealed for another Windows user or
  /// computer, for instance after copying the settings file).
  static String? open(String stored) {
    if (!isSealed(stored)) return stored;
    final backend = _backend;
    if (backend == null) {
      appLogger.w('ProtectedText: a sealed secret was found on a device that cannot open it');
      return null;
    }
    try {
      return utf8.decode(backend.unprotect(base64Decode(stored.substring(_prefix.length))));
    } catch (e) {
      appLogger.w('ProtectedText: a sealed secret could not be opened for this user', error: e);
      return null;
    }
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

// ── DPAPI through dart:ffi (crypt32.dll), Windows only ──

final class _DataBlob extends Struct {
  @Uint32()
  external int cbData;

  external Pointer<Uint8> pbData;
}

typedef _CryptNative =
    Int32 Function(
      Pointer<_DataBlob> dataIn,
      Pointer<Void> description,
      Pointer<_DataBlob> entropy,
      Pointer<Void> reserved,
      Pointer<Void> prompt,
      Uint32 flags,
      Pointer<_DataBlob> dataOut,
    );
typedef _CryptDart =
    int Function(
      Pointer<_DataBlob> dataIn,
      Pointer<Void> description,
      Pointer<_DataBlob> entropy,
      Pointer<Void> reserved,
      Pointer<Void> prompt,
      int flags,
      Pointer<_DataBlob> dataOut,
    );
typedef _LocalAllocNative = Pointer<Void> Function(Uint32 flags, IntPtr bytes);
typedef _LocalAllocDart = Pointer<Void> Function(int flags, int bytes);
typedef _LocalFreeNative = Pointer<Void> Function(Pointer<Void> memory);
typedef _LocalFreeDart = Pointer<Void> Function(Pointer<Void> memory);

class _Dpapi implements ProtectionBackend {
  _Dpapi() {
    final crypt32 = DynamicLibrary.open('crypt32.dll');
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    _protect = crypt32.lookupFunction<_CryptNative, _CryptDart>('CryptProtectData');
    _unprotect = crypt32.lookupFunction<_CryptNative, _CryptDart>('CryptUnprotectData');
    _localAlloc = kernel32.lookupFunction<_LocalAllocNative, _LocalAllocDart>('LocalAlloc');
    _localFree = kernel32.lookupFunction<_LocalFreeNative, _LocalFreeDart>('LocalFree');
  }

  static const int _lmemZeroInit = 0x0040;
  static const int _uiForbidden = 0x0001; // CRYPTPROTECT_UI_FORBIDDEN

  /// Ties the sealed values to this app: other programs that open DPAPI
  /// values in general don't have it.
  static final List<int> _entropy = utf8.encode('scrunchee-protected-text-v1');

  late final _CryptDart _protect;
  late final _CryptDart _unprotect;
  late final _LocalAllocDart _localAlloc;
  late final _LocalFreeDart _localFree;

  @override
  List<int> protect(List<int> data) => _call(_protect, data);

  @override
  List<int> unprotect(List<int> data) => _call(_unprotect, data);

  List<int> _call(_CryptDart function, List<int> data) {
    final input = _blob(data);
    final entropy = _blob(_entropy);
    final output = _localAlloc(_lmemZeroInit, sizeOf<_DataBlob>()).cast<_DataBlob>();
    try {
      if (output == nullptr) throw StateError('out of memory');
      final ok = function(input, nullptr, entropy, nullptr, nullptr, _uiForbidden, output);
      if (ok == 0) throw StateError('DPAPI refused the value');
      final result = Uint8List.fromList(output.ref.pbData.asTypedList(output.ref.cbData));
      _wipe(output.ref);
      _localFree(output.ref.pbData.cast());
      return result;
    } finally {
      _free(input);
      _free(entropy);
      if (output != nullptr) _localFree(output.cast());
    }
  }

  Pointer<_DataBlob> _blob(List<int> data) {
    final blob = _localAlloc(_lmemZeroInit, sizeOf<_DataBlob>()).cast<_DataBlob>();
    final bytes = _localAlloc(_lmemZeroInit, data.isEmpty ? 1 : data.length).cast<Uint8>();
    if (blob == nullptr || bytes == nullptr) throw StateError('out of memory');
    bytes.asTypedList(data.length).setAll(0, data);
    blob.ref
      ..cbData = data.length
      ..pbData = bytes;
    return blob;
  }

  void _free(Pointer<_DataBlob> blob) {
    _wipe(blob.ref);
    _localFree(blob.ref.pbData.cast());
    _localFree(blob.cast());
  }

  static void _wipe(_DataBlob blob) {
    if (blob.pbData != nullptr) blob.pbData.asTypedList(blob.cbData).fillRange(0, blob.cbData, 0);
  }
}
