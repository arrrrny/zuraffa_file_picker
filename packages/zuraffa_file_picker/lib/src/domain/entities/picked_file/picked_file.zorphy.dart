// dart format width=80
part of 'picked_file.dart';

// ignore_for_file: type=lint
final class _ZorphyCopyWithSentinel {
  const _ZorphyCopyWithSentinel();
}

const Object _sentinel = _ZorphyCopyWithSentinel();
bool _zorphyCopyWithIdentical(Object? a, Object? b) {
  return identical(a, b);
}

final class PickedFile
    implements ZorphyEntityBase<String>, ZorphyBoundedWireEncodable {
  const PickedFile.fromTrusted({
    required this.path,
    required this.name,
    required this.size,
    this.mimeType,
  });

  final String path;

  final String name;

  final int size;

  final String? mimeType;

  static const PickedFileLenses lenses = PickedFileLenses();

  static const ZorphySingleKeyDescriptor<PickedFile> descriptor =
      _PickedFileDescriptor._();

  static const String pathPointer = '/path';

  static const String namePointer = '/name';

  static const String sizePointer = '/size';

  static const String mimeTypePointer = '/mimeType';

  PickedFileCopyWith get copyWith => _PickedFileCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PickedFile &&
        this.path == other.path &&
        this.name == other.name &&
        this.size == other.size &&
        this.mimeType == other.mimeType;
  }

  @override
  int get hashCode => Object.hashAll([path, name, size, mimeType]);

  @override
  String toString() =>
      'PickedFile(path: ${path}, name: ${name}, size: ${size}, mimeType: ${mimeType})';

  String get principalKey => path;

  static ZorphyBoundaryResult<PickedFile> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
    int depth = 0,
    int maxDepth = 64,
  }) {
    final violations = <FieldViolation>[];
    var rawMap = raw;
    final persistedVersion = rawMap['schemaVersion'] ?? 1;
    if (persistedVersion is! int) {
      violations.add(
        FieldViolation(
          path: '/schemaVersion',
          expected: 'int',
          actual: _boundaryDescribe(persistedVersion),
        ),
      );
    } else if (persistedVersion > 1) {
      violations.add(
        FieldViolation(
          path: '/schemaVersion',
          expected: 'int <= 1',
          actual: _boundaryDescribe(persistedVersion),
        ),
      );
    } else if (persistedVersion < 1) {
      rawMap = rawMap;
    }
    if (rawMap.containsKey('schemaVersion')) {
      rawMap = Map<String, Object?>.of(rawMap)..remove('schemaVersion');
    }
    if (depth > maxDepth) {
      return BoundaryErr<PickedFile>(
        targetType: 'PickedFile',
        violations: <FieldViolation>[
          FieldViolation(
            path: '',
            expected: 'depth <= $maxDepth',
            actual: 'depth $depth',
            code: 'max_depth_exceeded',
          ),
        ],
      );
    }
    if (mode == ZorphyWireMode.strict) {
      for (final key in rawMap.keys) {
        if (!<String>{'path', 'name', 'size', 'mimeType'}.contains(key)) {
          violations.add(
            FieldViolation(
              path: '/${ZorphyPatchWire.pointerToken(key)}',
              expected: 'a declared field',
              actual: 'unknown key',
              code: 'unknown_field',
            ),
          );
        }
      }
    }
    final Object? raw_path = rawMap['path'];
    final String? _path = _boundaryAs<String>(
      raw_path,
      pathPointer,
      violations,
    );
    final Object? raw_name = rawMap['name'];
    final String? _name = _boundaryAs<String>(
      raw_name,
      namePointer,
      violations,
    );
    final Object? raw_size = rawMap['size'];
    final int? _size = _boundaryAs<int>(raw_size, sizePointer, violations);
    final Object? raw_mimeType = rawMap['mimeType'];
    String? _mimeType;
    if (raw_mimeType != null) {
      _mimeType = _boundaryAs<String>(
        raw_mimeType,
        mimeTypePointer,
        violations,
      );
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<PickedFile>(
        targetType: 'PickedFile',
        violations: violations,
      );
    }
    return BoundaryOk<PickedFile>(
      PickedFile.fromTrusted(
        path: _path!,
        name: _name!,
        size: _size!,
        mimeType: _mimeType,
      ),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding PickedFile',
      );
    }
    final map = <String, Object?>{};
    map['path'] = this.path;
    map['name'] = this.name;
    map['size'] = this.size;
    final _mimeType = this.mimeType;
    if (_mimeType != null) {
      map['mimeType'] = _mimeType;
    }
    return map;
  }

  static ZorphyBoundaryResult<PickedFile> fromJson(Map<String, dynamic> json) {
    return PickedFile.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [PickedFile].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<PickedFile, Object?>? resolvePath(String pointer) {
    return switch (pointer) {
      pathPointer => ZorphyLens<PickedFile, Object?>(
        path: pathPointer,
        get: (root) => root.path,
        set: (root, value) => root.copyWith(path: value as String),
      ),
      namePointer => ZorphyLens<PickedFile, Object?>(
        path: namePointer,
        get: (root) => root.name,
        set: (root, value) => root.copyWith(name: value as String),
      ),
      sizePointer => ZorphyLens<PickedFile, Object?>(
        path: sizePointer,
        get: (root) => root.size,
        set: (root, value) => root.copyWith(size: value as int),
      ),
      mimeTypePointer => ZorphyLens<PickedFile, Object?>(
        path: mimeTypePointer,
        get: (root) => root.mimeType,
        set: (root, value) => root.copyWith(mimeType: value as String?),
      ),
      _ => null,
    };
  }
}

abstract interface class PickedFileCopyWith {
  PickedFile call({
    String? path,
    String? name,
    int? size,
    Object? mimeType = _sentinel,
  });
}

final class _PickedFileCopyWith implements PickedFileCopyWith {
  const _PickedFileCopyWith(this._value);

  final PickedFile _value;

  @override
  PickedFile call({
    Object? path,
    Object? name,
    Object? size,
    Object? mimeType = _sentinel,
  }) {
    _value;
    return PickedFile.fromTrusted(
      path: path == null ? _value.path : path as String,
      name: name == null ? _value.name : name as String,
      size: size == null ? _value.size : size as int,
      mimeType: _zorphyCopyWithIdentical(mimeType, _sentinel)
          ? _value.mimeType
          : mimeType as String?,
    );
  }
}

final class PickedFilePatch implements ZorphyPatch<PickedFile> {
  PickedFilePatch({
    PatchValue<String> path = const PatchValue.unchanged(),
    PatchValue<String> name = const PatchValue.unchanged(),
    PatchValue<int> size = const PatchValue.unchanged(),
    PatchValue<String?> mimeType = const PatchValue.unchanged(),
  }) : path = path,
       name = name,
       size = size,
       mimeType = mimeType;

  final PatchValue<String> path;

  final PatchValue<String> name;

  final PatchValue<int> size;

  final PatchValue<String?> mimeType;

  PickedFilePatch withPath(String value) {
    return PickedFilePatch(
      path: PatchValue.set(value),
      name: this.name,
      size: this.size,
      mimeType: this.mimeType,
    );
  }

  PickedFilePatch withName(String value) {
    return PickedFilePatch(
      path: this.path,
      name: PatchValue.set(value),
      size: this.size,
      mimeType: this.mimeType,
    );
  }

  PickedFilePatch withSize(int value) {
    return PickedFilePatch(
      path: this.path,
      name: this.name,
      size: PatchValue.set(value),
      mimeType: this.mimeType,
    );
  }

  PickedFilePatch withMimeType(String? value) {
    return PickedFilePatch(
      path: this.path,
      name: this.name,
      size: this.size,
      mimeType: PatchValue.set(value),
    );
  }

  @override
  bool get isEmpty {
    return path.isUnchanged &&
        name.isUnchanged &&
        size.isUnchanged &&
        mimeType.isUnchanged;
  }

  @override
  bool get isNotEmpty {
    return !isEmpty;
  }

  @override
  Set<String> get changedPaths {
    final paths = <String>{};
    for (final pointer in this.path.changedPaths) {
      paths.add(
        pointer.isEmpty
            ? PickedFile.pathPointer
            : '${PickedFile.pathPointer}$pointer',
      );
    }
    for (final pointer in this.name.changedPaths) {
      paths.add(
        pointer.isEmpty
            ? PickedFile.namePointer
            : '${PickedFile.namePointer}$pointer',
      );
    }
    for (final pointer in this.size.changedPaths) {
      paths.add(
        pointer.isEmpty
            ? PickedFile.sizePointer
            : '${PickedFile.sizePointer}$pointer',
      );
    }
    for (final pointer in this.mimeType.changedPaths) {
      paths.add(
        pointer.isEmpty
            ? PickedFile.mimeTypePointer
            : '${PickedFile.mimeTypePointer}$pointer',
      );
    }
    return paths;
  }

  @override
  PickedFile apply(covariant PickedFile target) {
    if (isEmpty) return target;
    return target.copyWith(
      path: this.path.isUnchanged ? target.path : this.path.valueOrNull,
      name: this.name.isUnchanged ? target.name : this.name.valueOrNull,
      size: this.size.isUnchanged ? target.size : this.size.valueOrNull,
      mimeType: this.mimeType.isUnchanged
          ? target.mimeType
          : this.mimeType.valueOrNull,
    );
  }

  @override
  PickedFilePatch compose(ZorphyPatch<PickedFile> next) {
    if (next.isEmpty) return this;
    if (next is! PickedFilePatch) {
      throw ArgumentError.value(
        next,
        'next',
        'PickedFilePatch cannot compose ${next.runtimeType}',
      );
    }
    if (isEmpty) return next;
    return PickedFilePatch(
      path: next.path.isUnchanged ? this.path : next.path,
      name: next.name.isUnchanged ? this.name : next.name,
      size: next.size.isUnchanged ? this.size : next.size,
      mimeType: next.mimeType.isUnchanged ? this.mimeType : next.mimeType,
    );
  }

  @override
  PickedFilePatch invert(PickedFile before) {
    return PickedFilePatch(
      path: this.path.isUnchanged
          ? const PatchValue.unchanged()
          : PatchValue.set(before.path),
      name: this.name.isUnchanged
          ? const PatchValue.unchanged()
          : PatchValue.set(before.name),
      size: this.size.isUnchanged
          ? const PatchValue.unchanged()
          : PatchValue.set(before.size),
      mimeType: this.mimeType.isUnchanged
          ? const PatchValue.unchanged()
          : PatchValue.set(before.mimeType),
    );
  }

  @override
  Map<String, Object?> toWire() {
    final wire = <String, Object?>{};
    if (this.path.isSet) wire['path'] = this.path.valueOrNull;
    if (this.name.isSet) wire['name'] = this.name.valueOrNull;
    if (this.size.isSet) wire['size'] = this.size.valueOrNull;
    if (this.mimeType.isSet) wire['mimeType'] = this.mimeType.valueOrNull;
    return wire;
  }

  Map<String, Object?> toEnvelope({Object? principalKey}) {
    return <String, Object?>{
      'entityType': 'PickedFile',
      'patchKind': 'PickedFile',
      'principalKey': principalKey,
      'ops': toWire(),
    };
  }

  static PickedFilePatch diff(PickedFile previous, PickedFile next) {
    if (identical(previous, next)) return PickedFilePatch();
    final patch_path = previous.path != next.path
        ? PatchValue<String>.set(next.path)
        : const PatchValue<String>.unchanged();
    final patch_name = previous.name != next.name
        ? PatchValue<String>.set(next.name)
        : const PatchValue<String>.unchanged();
    final patch_size = previous.size != next.size
        ? PatchValue<int>.set(next.size)
        : const PatchValue<int>.unchanged();
    final patch_mimeType = previous.mimeType != next.mimeType
        ? PatchValue<String?>.set(next.mimeType)
        : const PatchValue<String?>.unchanged();
    return PickedFilePatch(
      path: patch_path,
      name: patch_name,
      size: patch_size,
      mimeType: patch_mimeType,
    );
  }

  static ZorphyBoundaryResult<PickedFilePatch> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
    int depth = 0,
    int maxDepth = 64,
  }) {
    final violations = <FieldViolation>[];
    final ops = ZorphyPatchWire.opsOf(raw, '', violations);
    final prefix = ZorphyPatchWire.opsPathOf(raw);
    PatchValue<String>? pathValue;
    if (ops != null && ops.containsKey('path')) {
      final Object? rawValue = ZorphyPatchWire.fieldValue(
        ops['path'],
        '$prefix/path',
        violations,
      );
      pathValue = (() {
        final pathDecoded = ZorphyPatchWire.as<String>(
          rawValue,
          '$prefix/path',
          violations,
        );
        return pathDecoded == null ? null : PatchValue<String>.set(pathDecoded);
      })();
    }
    PatchValue<String>? nameValue;
    if (ops != null && ops.containsKey('name')) {
      final Object? rawValue = ZorphyPatchWire.fieldValue(
        ops['name'],
        '$prefix/name',
        violations,
      );
      nameValue = (() {
        final nameDecoded = ZorphyPatchWire.as<String>(
          rawValue,
          '$prefix/name',
          violations,
        );
        return nameDecoded == null ? null : PatchValue<String>.set(nameDecoded);
      })();
    }
    PatchValue<int>? sizeValue;
    if (ops != null && ops.containsKey('size')) {
      final Object? rawValue = ZorphyPatchWire.fieldValue(
        ops['size'],
        '$prefix/size',
        violations,
      );
      sizeValue = (() {
        final sizeDecoded = ZorphyPatchWire.as<int>(
          rawValue,
          '$prefix/size',
          violations,
        );
        return sizeDecoded == null ? null : PatchValue<int>.set(sizeDecoded);
      })();
    }
    PatchValue<String?>? mimeTypeValue;
    if (ops != null && ops.containsKey('mimeType')) {
      final Object? rawValue = ZorphyPatchWire.fieldValue(
        ops['mimeType'],
        '$prefix/mimeType',
        violations,
      );
      mimeTypeValue = (() {
        if (rawValue == null) return PatchValue<String?>.set(null);
        final mimeTypeDecoded = ZorphyPatchWire.as<String>(
          rawValue,
          '$prefix/mimeType',
          violations,
        );
        return mimeTypeDecoded == null
            ? null
            : PatchValue<String?>.set(mimeTypeDecoded);
      })();
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<PickedFilePatch>(
        targetType: 'PickedFilePatch',
        violations: violations,
      );
    }
    return BoundaryOk<PickedFilePatch>(
      PickedFilePatch(
        path: pathValue ?? const PatchValue<String>.unchanged(),
        name: nameValue ?? const PatchValue<String>.unchanged(),
        size: sizeValue ?? const PatchValue<int>.unchanged(),
        mimeType: mimeTypeValue ?? const PatchValue<String?>.unchanged(),
      ),
    );
  }
}

class PickedFileMockData {
  PickedFileMockData._();

  static PickedFile single({int seed = 0, int depth = 0}) {
    return PickedFile.fromTrusted(
      path: 'path-${seed}',
      name: 'name-${seed}',
      size: seed % 97 + 753,
      mimeType: 'mimetype-${seed}',
    );
  }

  static PickedFile? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<PickedFile> list({int count = 10}) {
    return List<PickedFile>.generate(count, (index) => single(seed: index));
  }

  static PickedFilePatch samplePatch() {
    var patch = PickedFilePatch();
    patch = patch.withPath('path-${0}');
    patch = patch.withName('name-${0}');
    patch = patch.withSize(0 % 97 + 753);
    patch = patch.withMimeType('mimetype-${0}');
    return patch;
  }
}

class PickedFileWireFixtures {
  PickedFileWireFixtures._();

  static Map<String, Object?> validMap({int seed = 0}) {
    return PickedFileMockData.single(seed: seed).toWire();
  }

  static List<Map<String, Object?>> corruptMaps() {
    final base = validMap();
    final maps = <Map<String, Object?>>[];
    maps.add(Map<String, Object?>.of(base)..remove('path'));
    maps.add(Map<String, Object?>.of(base)..['path'] = 12345);
    maps.add(Map<String, Object?>.of(base)..remove('name'));
    maps.add(Map<String, Object?>.of(base)..['name'] = 12345);
    maps.add(Map<String, Object?>.of(base)..remove('size'));
    maps.add(Map<String, Object?>.of(base)..['size'] = 'not-an-int');
    maps.add(Map<String, Object?>.of(base)..['mimeType'] = 12345);
    return maps;
  }
}

String _boundaryDescribe(Object? value) {
  if (value == null) {
    return 'null';
  }
  final text = value.toString();
  final clipped = text.length > 60 ? '${text.substring(0, 60)}…' : text;
  return '${value.runtimeType} ("$clipped")';
}

T? _boundaryAs<T>(Object? value, String path, List<FieldViolation> violations) {
  if (value is T) {
    return value;
  }
  violations.add(
    FieldViolation(
      path: path,
      expected: '$T',
      actual: _boundaryDescribe(value),
    ),
  );
  return null;
}

/// Typed lenses over [PickedFile] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `PickedFile.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class PickedFileLenses {
  const PickedFileLenses();

  ZorphyLens<PickedFile, String> get path =>
      const ZorphyLens<PickedFile, String>(
        path: PickedFile.pathPointer,
        get: _getPath,
        set: _setPath,
      );

  static String _getPath(PickedFile root) => root.path;

  static PickedFile _setPath(PickedFile root, String value) =>
      root.copyWith(path: value);

  ZorphyLens<PickedFile, String> get name =>
      const ZorphyLens<PickedFile, String>(
        path: PickedFile.namePointer,
        get: _getName,
        set: _setName,
      );

  static String _getName(PickedFile root) => root.name;

  static PickedFile _setName(PickedFile root, String value) =>
      root.copyWith(name: value);

  ZorphyLens<PickedFile, int> get size => const ZorphyLens<PickedFile, int>(
    path: PickedFile.sizePointer,
    get: _getSize,
    set: _setSize,
  );

  static int _getSize(PickedFile root) => root.size;

  static PickedFile _setSize(PickedFile root, int value) =>
      root.copyWith(size: value);

  ZorphyLens<PickedFile, String?> get mimeType =>
      const ZorphyLens<PickedFile, String?>(
        path: PickedFile.mimeTypePointer,
        get: _getMimeType,
        set: _setMimeType,
      );

  static String? _getMimeType(PickedFile root) => root.mimeType;

  static PickedFile _setMimeType(PickedFile root, String? value) =>
      root.copyWith(mimeType: value);
}

/// Typed field descriptors over [PickedFile] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `PickedFileFields.all`.
abstract final class PickedFileFields {
  static const ZorphyField<PickedFile, String> path =
      ZorphyField<PickedFile, String>(
        name: 'path',
        jsonKey: 'path',
        pointer: PickedFile.pathPointer,
        get: _getPath,
        set: _setPath,
      );

  static const ZorphyField<PickedFile, String> name =
      ZorphyField<PickedFile, String>(
        name: 'name',
        jsonKey: 'name',
        pointer: PickedFile.namePointer,
        get: _getName,
        set: _setName,
      );

  static const ZorphyField<PickedFile, int> size = ZorphyField<PickedFile, int>(
    name: 'size',
    jsonKey: 'size',
    pointer: PickedFile.sizePointer,
    get: _getSize,
    set: _setSize,
  );

  static const ZorphyField<PickedFile, String?> mimeType =
      ZorphyField<PickedFile, String?>(
        name: 'mimeType',
        jsonKey: 'mimeType',
        pointer: PickedFile.mimeTypePointer,
        get: _getMimeType,
        set: _setMimeType,
      );

  static final List<ZorphyField<PickedFile, Object?>> all = List.unmodifiable([
    path.asObject,
    name.asObject,
    size.asObject,
    mimeType.asObject,
  ]);

  static String _getPath(PickedFile root) => root.path;

  static PickedFile _setPath(PickedFile root, String value) =>
      root.copyWith(path: value);

  static String _getName(PickedFile root) => root.name;

  static PickedFile _setName(PickedFile root, String value) =>
      root.copyWith(name: value);

  static int _getSize(PickedFile root) => root.size;

  static PickedFile _setSize(PickedFile root, int value) =>
      root.copyWith(size: value);

  static String? _getMimeType(PickedFile root) => root.mimeType;

  static PickedFile _setMimeType(PickedFile root, String? value) =>
      root.copyWith(mimeType: value);
}

/// The reflection-free descriptor for [PickedFile] (issue #251).
final class _PickedFileDescriptor
    implements
        ZorphySingleKeyDescriptor<PickedFile>,
        ZorphyPatchWireDecodable<PickedFile>,
        ZorphyKeyMapDigestible<PickedFile>,
        ZorphySingleKeyDigestible<PickedFile> {
  const _PickedFileDescriptor._();

  static final List<ZorphyDescriptorField<PickedFile, Object?>>
  _descriptorAllFields = [
    (ZorphyDescriptorField<PickedFile, Object?>(
      'path',
      (entity) => entity.path,
      (entity, value) => entity.copyWith(path: value as String),
    )),
    (ZorphyDescriptorField<PickedFile, Object?>(
      'name',
      (entity) => entity.name,
      (entity, value) => entity.copyWith(name: value as String),
    )),
    (ZorphyDescriptorField<PickedFile, Object?>(
      'size',
      (entity) => entity.size,
      (entity, value) => entity.copyWith(size: value as int),
    )),
    (ZorphyDescriptorField<PickedFile, Object?>(
      'mimeType',
      (entity) => entity.mimeType,
      (entity, value) => entity.copyWith(mimeType: value as String?),
    )),
  ];

  static final List<String> _descriptorPointers = [
    PickedFile.pathPointer,
    PickedFile.namePointer,
    PickedFile.sizePointer,
    PickedFile.mimeTypePointer,
  ];

  static final List<String> _descriptorWirePointers = [
    PickedFile.pathPointer,
    PickedFile.namePointer,
    PickedFile.sizePointer,
    PickedFile.mimeTypePointer,
  ];

  String get typeName {
    return 'PickedFile';
  }

  int get schemaVersion {
    return 1;
  }

  Map<String, Object?> Function(Map<String, Object?> raw, int fromVersion)?
  get migrateWire {
    return null;
  }

  List<ZorphyDescriptorField<PickedFile, Object?>> get principalKeyFields {
    return [
      ZorphyDescriptorField<PickedFile, Object?>(
        'path',
        (entity) => entity.path,
        (entity, value) => entity.copyWith(path: value as String),
      ),
    ];
  }

  ZorphyDescriptorField<PickedFile, Object?> get principalKeyField {
    return principalKeyFields.single;
  }

  Map<String, Object?> encodeKey(PickedFile entity) {
    return <String, Object?>{'path': entity.path};
  }

  ZorphyBoundaryResult<void> validateKey(PickedFile entity) {
    final violations = <FieldViolation>[];
    if (violations.isEmpty) return const BoundaryOk<void>(null);
    return BoundaryErr<void>(
      targetType: 'PickedFile',
      violations: List<FieldViolation>.unmodifiable(violations),
    );
  }

  String keyDigest(PickedFile entity) {
    return _keySegment('path', entity.path);
  }

  static String _keySegment(String field, Object? value) {
    final text = value == null ? '' : value.toString();
    final tag = value == null ? '~' : '=';
    return '${field.length}:$field^@$tag${text.length}:$text|';
  }

  String keyDigestOf(Object key) {
    if (key is! String) {
      throw ArgumentError.value(key, 'path', 'expected String');
    }
    return _keySegment('path', key);
  }

  Object? keyComponent(PickedFile entity, String field) {
    switch (field) {
      case 'path':
        return entity.path;
    }
    return null;
  }

  ZorphyBoundaryResult<String> decodeKey(Map<String, Object?> key) {
    final violations = <FieldViolation>[];
    final c0 = key['path'];
    if (c0 is! String) {
      violations.add(
        FieldViolation(
          path: PickedFile.pathPointer,
          expected: 'String',
          actual: c0 == null ? 'null' : c0.runtimeType.toString(),
          code: c0 == null ? 'missing_principal_key' : 'invalid_principal_key',
        ),
      );
    }
    if (violations.isNotEmpty) {
      return BoundaryErr(
        targetType: 'PickedFile',
        violations: List<FieldViolation>.unmodifiable(violations),
      );
    }
    return BoundaryOk(c0 as String);
  }

  List<ZorphyDescriptorField<PickedFile, Object?>> get fields {
    return [
      ZorphyDescriptorField<PickedFile, Object?>(
        'path',
        (entity) => entity.path,
        (entity, value) => entity.copyWith(path: value as String),
      ),
      ZorphyDescriptorField<PickedFile, Object?>(
        'name',
        (entity) => entity.name,
        (entity, value) => entity.copyWith(name: value as String),
      ),
      ZorphyDescriptorField<PickedFile, Object?>(
        'size',
        (entity) => entity.size,
        (entity, value) => entity.copyWith(size: value as int),
      ),
      ZorphyDescriptorField<PickedFile, Object?>(
        'mimeType',
        (entity) => entity.mimeType,
        (entity, value) => entity.copyWith(mimeType: value as String?),
      ),
    ];
  }

  List<ZorphyIndex<PickedFile>> get indexes {
    return const <ZorphyIndex<PickedFile>>[];
  }

  ZorphyPatch<PickedFile> diff(PickedFile previous, PickedFile next) {
    return PickedFilePatch.diff(previous, next);
  }

  PickedFile applyPatch(PickedFile entity, ZorphyPatch<PickedFile> patch) {
    return patch.apply(entity);
  }

  Map<String, Object?> toWire(PickedFile entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<PickedFile> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return PickedFile.fromWire(raw, mode: mode);
  }

  ZorphyBoundaryResult<ZorphyPatch<PickedFile>> patchFromWire(
    Map<String, Object?> raw,
  ) {
    return PickedFilePatch.fromWire(raw)
        .fold<ZorphyBoundaryResult<ZorphyPatch<PickedFile>>>(
          (value) => BoundaryOk<ZorphyPatch<PickedFile>>(value),
          (error) => BoundaryErr<ZorphyPatch<PickedFile>>(
            targetType: error.targetType,
            violations: error.violations,
          ),
        );
  }

  ZorphyBoundaryResult<String> keyDigestFromMap(Map<String, Object?> key) {
    final decoded = decodeKey(key);
    return decoded.fold<ZorphyBoundaryResult<String>>(
      (value) => BoundaryOk<String>(_keySegment('path', value)),
      (error) => BoundaryErr<String>(
        targetType: error.targetType,
        violations: error.violations,
      ),
    );
  }

  Object principalKeyOf(PickedFile entity) {
    return entity.path;
  }

  ZorphyDescriptorField<PickedFile, Object?>? fieldByPath(String jsonPointer) {
    return _descriptorByPointer(jsonPointer);
  }

  Set<String> conflictingPaths(
    ZorphyPatch<PickedFile> a,
    ZorphyPatch<PickedFile> b,
  ) {
    return a.conflictingPaths(b);
  }

  ZorphyPatch<PickedFile> composePatches(
    ZorphyPatch<PickedFile> base,
    ZorphyPatch<PickedFile> next,
  ) {
    return base.compose(next);
  }

  static ZorphyDescriptorField<PickedFile, Object?>? _descriptorByPointer(
    String pointer,
  ) {
    final trimmed = pointer.startsWith('/') ? pointer.substring(1) : pointer;
    final tokens = trimmed
        .split('/')
        .map((t) => t.replaceAll('~1', '/').replaceAll('~0', '~'))
        .toList();
    final canonical = '/${tokens.join('/')}';
    for (var i = 0; i < _descriptorAllFields.length; i++) {
      if (_descriptorPointers[i] == canonical ||
          _descriptorWirePointers[i] == canonical) {
        return _descriptorAllFields[i];
      }
    }
    return null;
  }
}
