import 'dart:ui';

import 'cross_section.dart';
import 'survey.dart';

/// A single stroke (polyline) in the sketch
class Stroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  const Stroke({
    required this.points,
    required this.color,
    this.strokeWidth = 2.0,
  });

  /// Create a copy with an additional point
  Stroke addPoint(Offset point) {
    return Stroke(
      points: [...points, point],
      color: color,
      strokeWidth: strokeWidth,
    );
  }

  /// Check if this stroke is empty
  bool get isEmpty => points.isEmpty;

  /// Check if this stroke has enough points to be visible
  bool get isVisible => points.length >= 2;

  /// Split this stroke by removing points near the eraser position.
  /// Returns a list of remaining stroke segments (may be empty, one, or multiple).
  List<Stroke> eraseAt(Offset eraserPos, double threshold) {
    if (points.isEmpty) return [];

    final segments = <Stroke>[];
    var currentSegmentPoints = <Offset>[];

    for (final point in points) {
      if ((point - eraserPos).distance < threshold) {
        // Point is within eraser range - end current segment
        if (currentSegmentPoints.length >= 2) {
          segments.add(
            Stroke(
              points: List.from(currentSegmentPoints),
              color: color,
              strokeWidth: strokeWidth,
            ),
          );
        }
        currentSegmentPoints = [];
      } else {
        // Point is outside eraser range - add to current segment
        currentSegmentPoints.add(point);
      }
    }

    // Add final segment if it has enough points
    if (currentSegmentPoints.length >= 2) {
      segments.add(
        Stroke(
          points: List.from(currentSegmentPoints),
          color: color,
          strokeWidth: strokeWidth,
        ),
      );
    }

    return segments;
  }
}

/// A collection of strokes and cross sections forming a complete sketch.
///
/// Positions are in metres relative to where the [anchor] station appears in
/// the sketch's view (the outline or the side view), with the y axis
/// pointing down, as PocketTopo stores its drawings. So the sketch moves
/// with the stations when reference points change.
class Sketch {
  final List<Stroke> strokes;
  final List<CrossSection> crossSections;

  /// The station positions are relative to, or null if none is set yet, as
  /// in a new sketch
  final Point? anchor;

  const Sketch({
    this.strokes = const [],
    this.crossSections = const [],
    this.anchor,
  });

  /// The station positions are taken relative to, given where the stations
  /// appear in the view: the [anchor] if [stations] places it, else the
  /// first of [candidates] that it places, as when the anchor station has
  /// been deleted. Null if there is none.
  Point? anchorIn(Map<Point, Offset> stations, Iterable<Point> candidates) {
    if (anchor case final anchor? when stations.containsKey(anchor)) {
      return anchor;
    }
    return candidates.where(stations.containsKey).firstOrNull;
  }

  /// Where the positions of this sketch start from in the view: where its
  /// [anchorIn] station appears, or the view's origin if there is none
  Offset originIn(Map<Point, Offset> stations, Iterable<Point> candidates) =>
      stations[anchorIn(stations, candidates)] ?? Offset.zero;

  /// A copy anchored at [anchor], with the same positions
  Sketch anchoredAt(Point anchor) =>
      Sketch(strokes: strokes, crossSections: crossSections, anchor: anchor);

  /// A copy with every position moved by [offset]
  Sketch moved(Offset offset) => Sketch(
    strokes: [
      for (final s in strokes)
        Stroke(
          points: [for (final p in s.points) p + offset],
          color: s.color,
          strokeWidth: s.strokeWidth,
        ),
    ],
    crossSections: [for (final c in crossSections) c.moved(offset)],
    anchor: anchor,
  );

  /// This sketch, with positions in the world coordinates of a view, made
  /// relative to its [anchorIn] station there. Unchanged if there is none.
  Sketch relativeTo(Map<Point, Offset> stations, Iterable<Point> candidates) {
    final anchor = anchorIn(stations, candidates);
    if (anchor == null) return this;
    return moved(-stations[anchor]!).anchoredAt(anchor);
  }

  /// Create a copy with an additional stroke
  Sketch addStroke(Stroke stroke) {
    if (!stroke.isVisible) return this;
    return Sketch(
      strokes: [...strokes, stroke],
      crossSections: crossSections,
      anchor: anchor,
    );
  }

  /// Create a copy without the last stroke (for undo)
  Sketch removeLastStroke() {
    if (strokes.isEmpty) return this;
    return Sketch(
      strokes: strokes.sublist(0, strokes.length - 1),
      crossSections: crossSections,
      anchor: anchor,
    );
  }

  /// Create a copy without the specified stroke
  Sketch removeStroke(Stroke stroke) {
    return Sketch(
      strokes: strokes.where((s) => s != stroke).toList(),
      crossSections: crossSections,
      anchor: anchor,
    );
  }

  /// Create a copy with an additional cross section
  Sketch addCrossSection(CrossSection crossSection) {
    return Sketch(
      strokes: strokes,
      crossSections: [...crossSections, crossSection],
      anchor: anchor,
    );
  }

  /// Erase at a point - splits any strokes that pass through the eraser area
  /// and removes cross sections whose station copy is in it.
  /// Returns null if nothing was erased, otherwise returns the new Sketch.
  Sketch? eraseAt(Offset point, double threshold) {
    final remainingCrossSections = [
      for (final c in crossSections)
        if ((c.position - point).distance >= threshold) c,
    ];
    bool anyChanged = remainingCrossSections.length != crossSections.length;
    final newStrokes = <Stroke>[];

    for (final stroke in strokes) {
      // Check if any point in this stroke is near the eraser
      bool strokeAffected = false;
      for (final p in stroke.points) {
        if ((p - point).distance < threshold) {
          strokeAffected = true;
          break;
        }
      }

      if (strokeAffected) {
        anyChanged = true;
        // Split the stroke and add remaining segments
        final segments = stroke.eraseAt(point, threshold);
        newStrokes.addAll(segments);
      } else {
        // Stroke not affected, keep as is
        newStrokes.add(stroke);
      }
    }

    if (!anyChanged) return null;
    return Sketch(
      strokes: newStrokes,
      crossSections: remainingCrossSections,
      anchor: anchor,
    );
  }

  /// Find stroke near a given point (for eraser)
  Stroke? findStrokeNear(Offset point, double threshold) {
    for (final stroke in strokes.reversed) {
      for (final p in stroke.points) {
        if ((p - point).distance < threshold) {
          return stroke;
        }
      }
    }
    return null;
  }

  /// Check if sketch is empty
  bool get isEmpty => strokes.isEmpty && crossSections.isEmpty;

  /// Get bounding box of all strokes and cross section stations (for export)
  Rect? get bounds {
    if (isEmpty) return null;

    double minX = double.infinity;
    double minY = double.infinity;
    double maxX = double.negativeInfinity;
    double maxY = double.negativeInfinity;

    for (final point in [
      for (final stroke in strokes) ...stroke.points,
      for (final crossSection in crossSections) crossSection.position,
    ]) {
      if (point.dx < minX) minX = point.dx;
      if (point.dy < minY) minY = point.dy;
      if (point.dx > maxX) maxX = point.dx;
      if (point.dy > maxY) maxY = point.dy;
    }

    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }
}

/// Available drawing colors (matching PocketTopo)
class SketchColors {
  static const Color black = Color(0xFF000000);
  static const Color brown = Color(0xFF8B4513);
  static const Color gray = Color(0xFF808080);
  static const Color blue = Color(0xFF0000FF);
  static const Color red = Color(0xFFFF0000);
  static const Color green = Color(0xFF008000);
  static const Color orange = Color(0xFFFF8C00);

  static const List<Color> all = [black, brown, gray, blue, red, green, orange];
}

/// Drawing mode for the sketch view
enum SketchMode {
  move, // Pan/zoom only, no drawing
  draw, // Drawing with selected color
  erase, // Erase parts of strokes by swiping
}
