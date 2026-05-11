import 'dart:math' as math;
import 'package:flutter/material.dart';

Color parseColor(String? value, [Color fallback = Colors.black]) {
  if (value == null || value.trim().isEmpty) return fallback;

  final v = value.trim().toLowerCase();

  const named = {
    'black': Colors.black,
    'negre': Colors.black,
    'negro': Colors.black,

    'white': Colors.white,
    'blanc': Colors.white,
    'blanco': Colors.white,

    'red': Colors.red,
    'vermell': Colors.red,
    'rojo': Colors.red,

    'green': Colors.green,
    'verd': Colors.green,
    'verde': Colors.green,

    'blue': Colors.blue,
    'blau': Colors.blue,
    'azul': Colors.blue,

    'yellow': Colors.yellow,
    'groc': Colors.yellow,
    'amarillo': Colors.yellow,

    'orange': Colors.orange,
    'taronja': Colors.orange,
    'naranja': Colors.orange,

    'purple': Colors.purple,
    'lila': Colors.purple,
    'morado': Colors.purple,

    'pink': Colors.pink,
    'rosa': Colors.pink,

    'grey': Colors.grey,
    'gray': Colors.grey,
    'gris': Colors.grey,

    'transparent': Colors.transparent,
  };

  if (named.containsKey(v)) return named[v]!;

  final hex = v.replaceAll('#', '').replaceAll('0x', '');

  if (hex.length == 6) {
    final parsed = int.tryParse('ff$hex', radix: 16);
    if (parsed != null) return Color(parsed);
  }

  if (hex.length == 8) {
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed != null) return Color(parsed);
  }

  return fallback;
}

abstract class Drawable {
  String id;
  bool selected;

  Drawable({
    required this.id,
    this.selected = false,
  });

  void draw(Canvas canvas, Size size);

  Map<String, dynamic> toJson();

  Paint selectionPaint() => Paint()
    ..color = Colors.deepOrange
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;
}

class LineDrawable extends Drawable {
  Offset start;
  Offset end;

  Color strokeColor;
  double strokeWidth;

  LineDrawable({
    required super.id,
    required this.start,
    required this.end,
    this.strokeColor = Colors.black,
    this.strokeWidth = 2,
    super.selected,
  });

  @override
  void draw(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = strokeColor
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(start, end, paint);

    if (selected) {
      canvas.drawCircle(start, 5, selectionPaint());
      canvas.drawCircle(end, 5, selectionPaint());
    }
  }

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'type': 'line',
        'x1': start.dx,
        'y1': start.dy,
        'x2': end.dx,
        'y2': end.dy,
        'strokeWidth': strokeWidth,
      };
}

enum FillGradientType {
  none,
  linear,
  radial,
}

FillGradientType parseGradientType(String? value) {
  switch ((value ?? '').toLowerCase()) {
    case 'linear':
    case 'lineal':
      return FillGradientType.linear;

    case 'radial':
      return FillGradientType.radial;

    default:
      return FillGradientType.none;
  }
}

class RectangleDrawable extends Drawable {
  Rect rect;

  Color strokeColor;
  double strokeWidth;

  Color fillColor;

  FillGradientType gradientType;
  Color gradientFrom;
  Color gradientTo;

  RectangleDrawable({
    required super.id,
    required this.rect,
    this.strokeColor = Colors.black,
    this.strokeWidth = 2,
    this.fillColor = Colors.transparent,
    this.gradientType = FillGradientType.none,
    this.gradientFrom = Colors.white,
    this.gradientTo = Colors.blue,
    super.selected,
  });

  @override
  void draw(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..style = PaintingStyle.fill;

    if (gradientType == FillGradientType.linear) {
      fillPaint.shader = LinearGradient(
        colors: [gradientFrom, gradientTo],
      ).createShader(rect);

      canvas.drawRect(rect, fillPaint);
    } else if (gradientType == FillGradientType.radial) {
      fillPaint.shader = RadialGradient(
        colors: [gradientFrom, gradientTo],
      ).createShader(rect);

      canvas.drawRect(rect, fillPaint);
    } else if (fillColor != Colors.transparent) {
      fillPaint.color = fillColor;
      canvas.drawRect(rect, fillPaint);
    }

    if (strokeWidth > 0) {
      final strokePaint = Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;

      canvas.drawRect(rect, strokePaint);
    }

    if (selected) {
      canvas.drawRect(rect.inflate(4), selectionPaint());
    }
  }

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'type': 'rectangle',
        'x': rect.left,
        'y': rect.top,
        'width': rect.width,
        'height': rect.height,
      };
}

class CircleDrawable extends Drawable {
  Offset center;

  double radius;

  Color strokeColor;
  double strokeWidth;

  Color fillColor;

  FillGradientType gradientType;
  Color gradientFrom;
  Color gradientTo;

  CircleDrawable({
    required super.id,
    required this.center,
    required this.radius,
    this.strokeColor = Colors.black,
    this.strokeWidth = 2,
    this.fillColor = Colors.transparent,
    this.gradientType = FillGradientType.none,
    this.gradientFrom = Colors.white,
    this.gradientTo = Colors.blue,
    super.selected,
  });

  @override
  void draw(Canvas canvas, Size size) {
    final bounds = Rect.fromCircle(
      center: center,
      radius: radius,
    );

    final fillPaint = Paint()
      ..style = PaintingStyle.fill;

    if (gradientType == FillGradientType.linear) {
      fillPaint.shader = LinearGradient(
        colors: [gradientFrom, gradientTo],
      ).createShader(bounds);

      canvas.drawCircle(center, radius, fillPaint);
    } else if (gradientType == FillGradientType.radial) {
      fillPaint.shader = RadialGradient(
        colors: [gradientFrom, gradientTo],
      ).createShader(bounds);

      canvas.drawCircle(center, radius, fillPaint);
    } else if (fillColor != Colors.transparent) {
      fillPaint.color = fillColor;
      canvas.drawCircle(center, radius, fillPaint);
    }

    if (strokeWidth > 0) {
      final strokePaint = Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;

      canvas.drawCircle(center, radius, strokePaint);
    }

    if (selected) {
      canvas.drawCircle(
        center,
        radius + 4,
        selectionPaint(),
      );
    }
  }

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'type': 'circle',
        'cx': center.dx,
        'cy': center.dy,
        'radius': radius,
      };
}

class TextDrawable extends Drawable {
  String text;

  Offset position;

  Color color;

  double fontSize;

  String fontFamily;

  bool bold;
  bool italic;

  TextDrawable({
    required super.id,
    required this.text,
    required this.position,
    this.color = Colors.black,
    this.fontSize = 24,
    this.fontFamily = 'Arial',
    this.bold = false,
    this.italic = false,
    super.selected,
  });

  @override
  void draw(Canvas canvas, Size size) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontFamily: fontFamily,
          fontWeight: bold
              ? FontWeight.bold
              : FontWeight.normal,
          fontStyle: italic
              ? FontStyle.italic
              : FontStyle.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final safePosition = Offset(
      position.dx.clamp(
        0,
        math.max(0, size.width - textPainter.width),
      ).toDouble(),

      position.dy.clamp(
        0,
        math.max(0, size.height - textPainter.height),
      ).toDouble(),
    );

    textPainter.paint(canvas, safePosition);

    if (selected) {
      canvas.drawRect(
        safePosition & textPainter.size,
        selectionPaint(),
      );
    }
  }

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'type': 'text',
        'text': text,
        'x': position.dx,
        'y': position.dy,
      };
}