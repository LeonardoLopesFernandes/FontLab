import '../truetype/truetype_outlines.dart';

sealed class OutlineCommand {
  const OutlineCommand();
}

class OutlineMove extends OutlineCommand {
  final double x;
  final double y;

  const OutlineMove(this.x, this.y);
}

class OutlineLine extends OutlineCommand {
  final double x;
  final double y;

  const OutlineLine(this.x, this.y);
}

class OutlineCubic extends OutlineCommand {
  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final double x;
  final double y;

  const OutlineCubic(this.x1, this.y1, this.x2, this.y2, this.x, this.y);
}

class OutlineClose extends OutlineCommand {
  const OutlineClose();
}

class OutlineContour {
  final double startX;
  final double startY;
  final List<OutlineCommand> commands;

  const OutlineContour(this.startX, this.startY, this.commands);
}

class OutlineGlyph {
  final List<OutlineContour> contours;

  const OutlineGlyph(this.contours);
}

OutlineGlyph buildOutlineGlyph(List<TtContour> contours) {
  final result = <OutlineContour>[];
  for (final contour in contours) {
    final built = _convertContour(contour);
    if (built != null) result.add(built);
  }
  return OutlineGlyph(result);
}

OutlineContour? _convertContour(TtContour contour) {
  final points = contour.points;
  if (points.isEmpty) return null;

  var startIndex = -1;
  for (var i = 0; i < points.length; i++) {
    if (points[i].onCurve) {
      startIndex = i;
      break;
    }
  }

  final TtPoint start;
  final List<TtPoint> sequence;
  if (startIndex >= 0) {
    start = points[startIndex];
    sequence = [start];
    for (var i = 1; i < points.length; i++) {
      sequence.add(points[(startIndex + i) % points.length]);
    }
  } else {
    final first = points.first;
    final last = points.last;
    start = TtPoint((last.x + first.x) / 2, (last.y + first.y) / 2, true);
    sequence = [start, ...points];
  }

  final commands = <OutlineCommand>[];
  var currentX = start.x;
  var currentY = start.y;
  var index = 1;
  while (index < sequence.length) {
    final point = sequence[index];
    if (point.onCurve) {
      commands.add(OutlineLine(point.x, point.y));
      currentX = point.x;
      currentY = point.y;
      index++;
      continue;
    }

    final control = point;
    final next = index + 1 < sequence.length ? sequence[index + 1] : start;
    if (!next.onCurve) {
      final endX = (control.x + next.x) / 2;
      final endY = (control.y + next.y) / 2;
      _addQuadratic(
        commands,
        currentX,
        currentY,
        control.x,
        control.y,
        endX,
        endY,
      );
      currentX = endX;
      currentY = endY;
      index++;
    } else {
      _addQuadratic(
        commands,
        currentX,
        currentY,
        control.x,
        control.y,
        next.x,
        next.y,
      );
      currentX = next.x;
      currentY = next.y;
      index += 2;
    }
  }
  commands.add(const OutlineClose());

  return OutlineContour(start.x, start.y, commands);
}

void _addQuadratic(
  List<OutlineCommand> commands,
  double x0,
  double y0,
  double controlX,
  double controlY,
  double x1,
  double y1,
) {
  final c1x = x0 + (controlX - x0) * 2 / 3;
  final c1y = y0 + (controlY - y0) * 2 / 3;
  final c2x = x1 + (controlX - x1) * 2 / 3;
  final c2y = y1 + (controlY - y1) * 2 / 3;
  commands.add(OutlineCubic(c1x, c1y, c2x, c2y, x1, y1));
}
