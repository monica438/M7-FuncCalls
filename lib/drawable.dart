import 'package:flutter/material.dart';

abstract class Drawable {
  void draw(Canvas canvas);
  void drawSelected(Canvas canvas) {}
  bool contains(Offset point);
  Drawable copyWithPrompt({
    Color? color,
    Color? strokeColor,
    double? strokeWidth,
    double? scale,
    Offset? moveTo,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    List<Color>? gradientColors,
  });
}

class Line extends Drawable {
  final Offset start;
  final Offset end;
  final Color color;
  final double strokeWidth;

  Line({
    required this.start,
    required this.end,
    this.color = Colors.black,
    this.strokeWidth = 2,
  });

  @override
  void draw(Canvas canvas) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(start, end, paint);
  }

  @override
  void drawSelected(Canvas canvas) {
    final paint = Paint()
      ..color = Colors.blue
      ..strokeWidth = strokeWidth + 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(start, end, paint);
  }

  @override
  bool contains(Offset point) {
    final dx = end.dx - start.dx;
    final dy = end.dy - start.dy;
    if (dx == 0 && dy == 0) return (point - start).distance <= 10;
    final t = ((point.dx - start.dx) * dx + (point.dy - start.dy) * dy) /
        (dx * dx + dy * dy);
    final clamped = t.clamp(0.0, 1.0);
    final closest = Offset(start.dx + clamped * dx, start.dy + clamped * dy);
    return (point - closest).distance <= 10;
  }

  @override
  Drawable copyWithPrompt({
    Color? color,
    Color? strokeColor,
    double? strokeWidth,
    double? scale,
    Offset? moveTo,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    List<Color>? gradientColors,
  }) {
    Offset newStart = start;
    Offset newEnd = end;
    if (scale != null && scale > 0) {
      final mid = Offset((start.dx + end.dx) / 2, (start.dy + end.dy) / 2);
      newStart = mid + (start - mid) * scale;
      newEnd = mid + (end - mid) * scale;
    }
    if (moveTo != null) {
      final mid = Offset((newStart.dx + newEnd.dx) / 2, (newStart.dy + newEnd.dy) / 2);
      final delta = moveTo - mid;
      newStart += delta;
      newEnd += delta;
    }
    return Line(
      start: newStart,
      end: newEnd,
      color: color ?? strokeColor ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
    );
  }
}

class Rectangle extends Drawable {
  final Offset topLeft;
  final Offset bottomRight;
  final Color color;
  final Color strokeColor;
  final double strokeWidth;
  final List<Color>? gradientColors;

  Rectangle({
    required this.topLeft,
    required this.bottomRight,
    this.color = Colors.red,
    this.strokeColor = Colors.black,
    this.strokeWidth = 2,
    this.gradientColors,
  });

  Rect get rect => Rect.fromPoints(topLeft, bottomRight);

  @override
  void draw(Canvas canvas) {
    final r = rect;
    final fillPaint = Paint()..style = PaintingStyle.fill;
    if (gradientColors != null && gradientColors!.length >= 2) {
      fillPaint.shader = LinearGradient(
        colors: gradientColors!,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(r);
    } else {
      fillPaint.color = color;
    }
    canvas.drawRect(r, fillPaint);

    final borderPaint = Paint()
      ..color = strokeColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawRect(r, borderPaint);
  }

  @override
  void drawSelected(Canvas canvas) {
    final paint = Paint()
      ..color = Colors.blue
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    canvas.drawRect(rect.inflate(5), paint);
  }

  @override
  bool contains(Offset point) => rect.contains(point);

  @override
  Drawable copyWithPrompt({
    Color? color,
    Color? strokeColor,
    double? strokeWidth,
    double? scale,
    Offset? moveTo,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    List<Color>? gradientColors,
  }) {
    Rect r = rect;
    if (scale != null && scale > 0) {
      final c = r.center;
      r = Rect.fromCenter(center: c, width: r.width * scale, height: r.height * scale);
    }
    if (moveTo != null) {
      r = Rect.fromCenter(center: moveTo, width: r.width, height: r.height);
    }
    return Rectangle(
      topLeft: r.topLeft,
      bottomRight: r.bottomRight,
      color: color ?? this.color,
      strokeColor: strokeColor ?? this.strokeColor,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      gradientColors: gradientColors ?? this.gradientColors,
    );
  }
}

class Circle extends Drawable {
  final Offset center;
  final double radius;
  final Color color;
  final Color strokeColor;
  final double strokeWidth;
  final List<Color>? gradientColors;

  Circle({
    required this.center,
    required this.radius,
    this.color = Colors.red,
    this.strokeColor = Colors.black,
    this.strokeWidth = 2,
    this.gradientColors,
  });

  @override
  void draw(Canvas canvas) {
    final area = Rect.fromCircle(center: center, radius: radius);
    final fillPaint = Paint()..style = PaintingStyle.fill;
    if (gradientColors != null && gradientColors!.length >= 2) {
      fillPaint.shader = LinearGradient(
        colors: gradientColors!,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(area);
    } else {
      fillPaint.color = color;
    }
    canvas.drawCircle(center, radius, fillPaint);

    final borderPaint = Paint()
      ..color = strokeColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, radius, borderPaint);
  }

  @override
  void drawSelected(Canvas canvas) {
    final paint = Paint()
      ..color = Colors.blue
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, radius + 5, paint);
  }

  @override
  bool contains(Offset point) => (point - center).distance <= radius;

  @override
  Drawable copyWithPrompt({
    Color? color,
    Color? strokeColor,
    double? strokeWidth,
    double? scale,
    Offset? moveTo,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    List<Color>? gradientColors,
  }) {
    return Circle(
      center: moveTo ?? center,
      radius: scale != null && scale > 0 ? radius * scale : radius,
      color: color ?? this.color,
      strokeColor: strokeColor ?? this.strokeColor,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      gradientColors: gradientColors ?? this.gradientColors,
    );
  }
}

class TextElement extends Drawable {
  final String text;
  final Offset position;
  final Color color;
  final double fontSize;
  final FontWeight fontWeight;
  final FontStyle fontStyle;

  TextElement({
    required this.text,
    required this.position,
    this.color = Colors.black,
    this.fontSize = 18,
    this.fontWeight = FontWeight.normal,
    this.fontStyle = FontStyle.normal,
  });

  @override
  void draw(Canvas canvas) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
          fontStyle: fontStyle,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, position);
  }

  @override
  void drawSelected(Canvas canvas) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: fontSize)),
      textDirection: TextDirection.ltr,
    )..layout();
    final rect = Rect.fromLTWH(position.dx, position.dy, painter.width, painter.height).inflate(5);
    final paint = Paint()
      ..color = Colors.blue
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawRect(rect, paint);
  }

  @override
  bool contains(Offset point) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: fontSize)),
      textDirection: TextDirection.ltr,
    )..layout();
    return Rect.fromLTWH(position.dx, position.dy, painter.width, painter.height).inflate(8).contains(point);
  }

  @override
  Drawable copyWithPrompt({
    Color? color,
    Color? strokeColor,
    double? strokeWidth,
    double? scale,
    Offset? moveTo,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    List<Color>? gradientColors,
  }) {
    return TextElement(
      text: text,
      position: moveTo ?? position,
      color: color ?? this.color,
      fontSize: fontSize ?? (scale != null && scale > 0 ? this.fontSize * scale : this.fontSize),
      fontWeight: fontWeight ?? this.fontWeight,
      fontStyle: fontStyle ?? this.fontStyle,
    );
  }
}