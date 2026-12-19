import 'dart:typed_data';
import 'dart:ui';

import '../models/cross_section.dart';
import '../models/sketch.dart';
import '../models/survey.dart';

/// Binary serialization for Sketch and Stroke classes.
/// Provides efficient storage format for sketch data.
///
/// Sketches are drawn in world coordinates, which start from the reference
/// point's east and north, so they can be millions of metres. Version 3
/// stores positions as float64: as float32, the earlier versions keep them
/// only to a quarter metre there.
class SketchSerializer {
  /// Binary format version written: 2 added cross sections, 3 stores
  /// positions as float64 rather than float32
  static const int formatVersion = 3;

  /// Bytes of a serialized coordinate in [version]
  static int _coordinateSize(int version) => version >= 3 ? 8 : 4;

  static double _getCoordinate(ByteData buffer, int offset, int version) =>
      version >= 3
          ? buffer.getFloat64(offset, Endian.little)
          : buffer.getFloat32(offset, Endian.little);

  /// Serialize a stroke to bytes.
  /// Format: [color:4][width:4][pointCount:4][points:N*16]
  static Uint8List strokeToBytes(Stroke stroke) {
    final buffer = ByteData(12 + stroke.points.length * 16);
    // ignore: deprecated_member_use
    buffer.setUint32(0, stroke.color.value, Endian.little);
    buffer.setFloat32(4, stroke.strokeWidth, Endian.little);
    buffer.setUint32(8, stroke.points.length, Endian.little);
    for (int i = 0; i < stroke.points.length; i++) {
      buffer.setFloat64(12 + i * 16, stroke.points[i].dx, Endian.little);
      buffer.setFloat64(12 + i * 16 + 8, stroke.points[i].dy, Endian.little);
    }
    return buffer.buffer.asUint8List();
  }

  /// Deserialize a stroke of a sketch in format [version] from bytes,
  /// returning the stroke and bytes consumed.
  static (Stroke, int) strokeFromBytes(Uint8List data, int offset,
      {int version = formatVersion}) {
    final buffer = ByteData.view(data.buffer, data.offsetInBytes + offset);
    final colorValue = buffer.getUint32(0, Endian.little);
    final width = buffer.getFloat32(4, Endian.little);
    final pointCount = buffer.getUint32(8, Endian.little);
    final size = _coordinateSize(version);
    final points = <Offset>[];
    for (int i = 0; i < pointCount; i++) {
      final dx = _getCoordinate(buffer, 12 + i * 2 * size, version);
      final dy = _getCoordinate(buffer, 12 + i * 2 * size + size, version);
      points.add(Offset(dx, dy));
    }
    final bytesConsumed = 12 + pointCount * 2 * size;
    // ignore: deprecated_member_use
    return (
      Stroke(points: points, color: Color(colorValue), strokeWidth: width),
      bytesConsumed
    );
  }

  /// Size of a serialized cross section in bytes in format [version]
  static int _crossSectionSize(int version) =>
      17 + 2 * _coordinateSize(version);

  /// Serialize a cross section to bytes.
  /// Format: [corridorId:8][pointId:8][x:8][y:8][kind:1]
  static Uint8List crossSectionToBytes(CrossSection crossSection) {
    final buffer = ByteData(_crossSectionSize(formatVersion));
    buffer.setFloat64(
        0, crossSection.station.corridorId.toDouble(), Endian.little);
    buffer.setFloat64(8, crossSection.station.pointId.toDouble(), Endian.little);
    buffer.setFloat64(16, crossSection.position.dx, Endian.little);
    buffer.setFloat64(24, crossSection.position.dy, Endian.little);
    buffer.setUint8(32, crossSection.kind.index);
    return buffer.buffer.asUint8List();
  }

  /// Deserialize a cross section of a sketch in format [version] from bytes
  /// at [offset]
  static CrossSection crossSectionFromBytes(Uint8List data, int offset,
      {int version = formatVersion}) {
    final buffer = ByteData.view(data.buffer, data.offsetInBytes + offset);
    final size = _coordinateSize(version);
    return CrossSection(
      station: Point(
        _stationNumber(buffer.getFloat64(0, Endian.little)),
        _stationNumber(buffer.getFloat64(8, Endian.little)),
      ),
      position: Offset(
        _getCoordinate(buffer, 16, version),
        _getCoordinate(buffer, 16 + size, version),
      ),
      kind: CrossSectionKind.values[buffer.getUint8(16 + 2 * size)],
    );
  }

  /// A station number read back as an int if it is whole, as station IDs
  /// usually are, so it prints as "1.2" rather than "1.0.2.0"
  static num _stationNumber(double value) =>
      value == value.roundToDouble() ? value.toInt() : value;

  /// Serialize a sketch to bytes.
  /// Format: [version:1][strokeCount:4][strokes...]
  ///         [crossSectionCount:4][crossSections...]
  static Uint8List sketchToBytes(Sketch sketch) {
    final parts = <Uint8List>[
      for (final stroke in sketch.strokes) strokeToBytes(stroke),
    ];
    final strokesSize = parts.fold(0, (size, bytes) => size + bytes.length);
    final crossSectionSize = _crossSectionSize(formatVersion);
    final crossSectionsSize = sketch.crossSections.length * crossSectionSize;

    final result = Uint8List(5 + strokesSize + 4 + crossSectionsSize);
    result[0] = formatVersion;
    final view = ByteData.view(result.buffer);
    view.setUint32(1, sketch.strokes.length, Endian.little);

    int offset = 5;
    for (final bytes in parts) {
      result.setRange(offset, offset + bytes.length, bytes);
      offset += bytes.length;
    }

    view.setUint32(offset, sketch.crossSections.length, Endian.little);
    offset += 4;
    for (final crossSection in sketch.crossSections) {
      result.setRange(offset, offset + crossSectionSize,
          crossSectionToBytes(crossSection));
      offset += crossSectionSize;
    }

    return result;
  }

  /// Deserialize a sketch from bytes. Version 1 sketches have strokes only;
  /// versions 1 and 2 store positions as float32.
  static Sketch sketchFromBytes(Uint8List data) {
    if (data.isEmpty) return const Sketch();

    final version = data[0];
    if (version < 1 || version > formatVersion) {
      throw FormatException('Unknown sketch format version: $version');
    }

    final view = ByteData.view(data.buffer, data.offsetInBytes);
    final strokeCount = view.getUint32(1, Endian.little);

    final strokes = <Stroke>[];
    int offset = 5;
    for (int i = 0; i < strokeCount; i++) {
      final (stroke, bytesConsumed) =
          strokeFromBytes(data, offset, version: version);
      strokes.add(stroke);
      offset += bytesConsumed;
    }
    if (version == 1) return Sketch(strokes: strokes);

    final crossSectionCount = view.getUint32(offset, Endian.little);
    offset += 4;
    final crossSectionSize = _crossSectionSize(version);
    final crossSections = [
      for (int i = 0; i < crossSectionCount; i++)
        crossSectionFromBytes(data, offset + i * crossSectionSize,
            version: version),
    ];

    return Sketch(strokes: strokes, crossSections: crossSections);
  }
}
