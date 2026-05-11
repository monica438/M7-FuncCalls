import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'constants.dart';
import 'drawable.dart';

const functionCallingModel = 'granite3.3:2b';
const jsonFixModel = 'granite3.3:2b';

class AppData extends ChangeNotifier {
  String _responseText =
      "Benvingut. Demana dibuixos com: "
      "'dibuixa un cercle blau al centre', "
      "'fes una línia diagonal vermella de gruix 5', "
      "'posa el text Hola en negreta a la meitat'.";

  bool _isLoading = false;

  http.Client? _client;
  IOClient? _ioClient;
  HttpClient? _httpClient;

  StreamSubscription<String>? _streamSubscription;

  final List<Drawable> drawables = [];

  String? selectedId;

  int _nextId = 1;

  double canvasWidth = 900;
  double canvasHeight = 600;

  String get responseText =>
      _isLoading
          ? "Esperant ...\n\n$_responseText"
          : _responseText;

  bool get isLoading => _isLoading;

  AppData() {
    _httpClient = HttpClient();
    _ioClient = IOClient(_httpClient!);
    _client = _ioClient;
  }

  // =========================================================
  // STATE
  // =========================================================

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _append(String text) {
    _responseText = '$_responseText\n$text';
    notifyListeners();
  }

  String _newId(String prefix) => '$prefix${_nextId++}';

  // =========================================================
  // SAFE CANVAS HELPERS
  // =========================================================

  double _clamp(double v, double min, double max) {
    if (max < min) return min;
    return math.max(min, math.min(max, v));
  }

  double _safeStroke(double value) {
    return _clamp(
      value.isFinite ? value : 2,
      0,
      80,
    );
  }

  Offset _clampPoint(
    Offset p, {
    double inset = 0,
  }) {
    return Offset(
      _clamp(
        p.dx,
        inset,
        canvasWidth - inset,
      ),
      _clamp(
        p.dy,
        inset,
        canvasHeight - inset,
      ),
    );
  }

  LineDrawable _safeLine({
    required String id,
    required Offset start,
    required Offset end,
    required Color strokeColor,
    required double strokeWidth,
  }) {
    final sw = _safeStroke(strokeWidth);

    final inset = sw / 2;

    return LineDrawable(
      id: id,
      start: _clampPoint(start, inset: inset),
      end: _clampPoint(end, inset: inset),
      strokeColor: strokeColor,
      strokeWidth: sw,
    );
  }

  Rect _safeRect(
    double x,
    double y,
    double w,
    double h,
    double strokeWidth,
  ) {
    final sw = _safeStroke(strokeWidth);

    final inset = sw / 2;

    final double maxW = math.max(
      1.0,
      canvasWidth - inset * 2,
    ).toDouble();

    final double maxH = math.max(
      1.0,
      canvasHeight - inset * 2,
    ).toDouble();

    final safeW = _clamp(
      w.abs(),
      1,
      maxW,
    );

    final safeH = _clamp(
      h.abs(),
      1,
      maxH,
    );

    final safeX = _clamp(
      x,
      inset,
      canvasWidth - inset - safeW,
    );

    final safeY = _clamp(
      y,
      inset,
      canvasHeight - inset - safeH,
    );

    return Rect.fromLTWH(
      safeX,
      safeY,
      safeW,
      safeH,
    );
  }

  CircleDrawable _safeCircle({
    required String id,
    required Offset center,
    required double radius,
    required Color strokeColor,
    required double strokeWidth,
    required Color fillColor,
    required FillGradientType gradientType,
    required Color gradientFrom,
    required Color gradientTo,
  }) {
    final sw = _safeStroke(strokeWidth);

    final inset = sw / 2;

    final double maxRadius = math.max(
      1.0,
      math.min(canvasWidth, canvasHeight) / 2 - inset,
    ).toDouble();

    final safeRadius = _clamp(
      radius.abs(),
      1,
      maxRadius,
    );

    final safeCenter = Offset(
      _clamp(
        center.dx,
        safeRadius + inset,
        canvasWidth - safeRadius - inset,
      ),
      _clamp(
        center.dy,
        safeRadius + inset,
        canvasHeight - safeRadius - inset,
      ),
    );

    return CircleDrawable(
      id: id,
      center: safeCenter,
      radius: safeRadius,
      strokeColor: strokeColor,
      strokeWidth: sw,
      fillColor: fillColor,
      gradientType: gradientType,
      gradientFrom: gradientFrom,
      gradientTo: gradientTo,
    );
  }

  Offset _safeTextPosition(Offset p) {
    return Offset(
      _clamp(p.dx, 0, canvasWidth),
      _clamp(p.dy, 0, canvasHeight),
    );
  }

  void _keepDrawableInsideCanvas(Drawable d) {
    if (d is LineDrawable) {
      final safe = _safeLine(
        id: d.id,
        start: d.start,
        end: d.end,
        strokeColor: d.strokeColor,
        strokeWidth: d.strokeWidth,
      );

      d.start = safe.start;
      d.end = safe.end;
      d.strokeWidth = safe.strokeWidth;
    }

    else if (d is RectangleDrawable) {
      d.strokeWidth = _safeStroke(d.strokeWidth);

      d.rect = _safeRect(
        d.rect.left,
        d.rect.top,
        d.rect.width,
        d.rect.height,
        d.strokeWidth,
      );
    }

    else if (d is CircleDrawable) {
      final safe = _safeCircle(
        id: d.id,
        center: d.center,
        radius: d.radius,
        strokeColor: d.strokeColor,
        strokeWidth: d.strokeWidth,
        fillColor: d.fillColor,
        gradientType: d.gradientType,
        gradientFrom: d.gradientFrom,
        gradientTo: d.gradientTo,
      );

      d.center = safe.center;
      d.radius = safe.radius;
      d.strokeWidth = safe.strokeWidth;
    }

    else if (d is TextDrawable) {
      d.position = _safeTextPosition(d.position);

      d.fontSize = _clamp(
        d.fontSize,
        6,
        200,
      );
    }
  }

  // =========================================================
  // ARGUMENT HELPERS
  // =========================================================

  String _arg(
    Map<String, dynamic> p,
    String key, [
    String fallback = '',
  ]) {
    return (p[key] ?? fallback).toString();
  }

  double _doubleArg(
    Map<String, dynamic> p,
    String key,
    double fallback, {
    bool isX = true,
  }) {
    if (!p.containsKey(key)) return fallback;

    return _coord(
      p[key],
      isX: isX,
      fallback: fallback,
    );
  }

  double _numArg(
    Map<String, dynamic> p,
    String key,
    double fallback,
  ) {
    final v = p[key];

    if (v is num) return v.toDouble();

    final txt = v?.toString().replaceAll(',', '.').trim() ?? '';

    final match = RegExp(r'-?\d+(\.\d+)?').firstMatch(txt);

    return match == null
        ? fallback
        : double.tryParse(match.group(0)!) ?? fallback;
  }

  bool _boolArg(
    Map<String, dynamic> p,
    String key,
    bool fallback,
  ) {
    final v = p[key];

    if (v is bool) return v;

    final txt = v?.toString().toLowerCase() ?? '';

    if (['true', 'si', 'sí', 'yes', 'bold'].contains(txt)) {
      return true;
    }

    if (['false', 'no'].contains(txt)) {
      return false;
    }

    return fallback;
  }

  double _coord(
    dynamic value, {
    required bool isX,
    required double fallback,
  }) {
    final max = isX
        ? canvasWidth
        : canvasHeight;

    if (value is num) {
      return value.toDouble();
    }

    final text = value?.toString().toLowerCase().trim() ?? '';

    if (text.isEmpty) {
      return fallback;
    }

    if (text.contains('%')) {
      final n = _extractNumber(text, fallback: 0);

      return max * n / 100.0;
    }

    if ([
      'centre',
      'centro',
      'center',
      'meitat',
      'mitad',
      'half'
    ].any(text.contains)) {
      return max / 2;
    }

    return _extractNumber(
      text,
      fallback: fallback,
    );
  }

  double _extractNumber(
    String text, {
    required double fallback,
  }) {
    final match = RegExp(r'-?\d+(\.\d+)?')
        .firstMatch(text.replaceAll(',', '.'));

    return match == null
        ? fallback
        : double.tryParse(match.group(0)!) ?? fallback;
  }

  // =========================================================
  // MAIN FUNCTION
  // =========================================================

  Future<void> callWithCustomTools({
    required String userPrompt,
  }) async {
    setLoading(true);

    try {
      await _fallbackLocalDrawing(userPrompt);
    } catch (e) {
      _append('Error: $e');
    } finally {
      setLoading(false);
    }
  }

  // =========================================================
  // LOCAL DRAWING
  // =========================================================

  Future<void> _fallbackLocalDrawing(String prompt) async {
    final t = prompt.toLowerCase();

    final strokeColor = _guessColor(t);

    final fillColor = _guessFillColor(t);

    final strokeWidth = _guessStrokeWidth(
      t,
      fallback: 3,
    );

    // ==========================================
    // LINE
    // ==========================================

    if (t.contains('line')) {
      final id = _newId('line');

      final line = _safeLine(
        id: id,

        start: const Offset(0, 0),

        end: Offset(
          canvasWidth,
          canvasHeight,
        ),

        strokeColor: parseColor(strokeColor),

        strokeWidth: strokeWidth,
      );

      drawables.add(line);

      _select(id);

      _append('Línia creada: $id');

      notifyListeners();

      return;
    }

    // ==========================================
    // RECTANGLE
    // ==========================================

    if (t.contains('rectangle') ||
        t.contains('quadre')) {
      final id = _newId('rect');

      final rect = RectangleDrawable(
        id: id,

        rect: _safeRect(
          100,
          100,
          250,
          150,
          strokeWidth,
        ),

        strokeColor: parseColor(strokeColor),

        strokeWidth: strokeWidth,

        fillColor: parseColor(
          fillColor,
          Colors.transparent,
        ),
      );

      drawables.add(rect);

      _select(id);

      _append('Rectangle creat: $id');

      notifyListeners();

      return;
    }

    // ==========================================
    // CIRCLE
    // ==========================================

    if (t.contains('circle') ||
        t.contains('cercle')) {
      final id = _newId('circle');

      final circle = _safeCircle(
        id: id,

        center: Offset(
          canvasWidth / 2,
          canvasHeight / 2,
        ),

        radius: 80,

        strokeColor: parseColor(strokeColor),

        strokeWidth: strokeWidth,

        fillColor: parseColor(
          fillColor,
          Colors.transparent,
        ),

        gradientType: FillGradientType.none,

        gradientFrom: Colors.white,

        gradientTo: Colors.blue,
      );

      drawables.add(circle);

      _select(id);

      _append('Cercle creat: $id');

      notifyListeners();

      return;
    }

    // ==========================================
    // TEXT
    // ==========================================

    if (t.contains('text') ||
        t.contains('texto')) {
      final id = _newId('text');

      final text = TextDrawable(
        id: id,

        text: 'Hola',

        position: _safeTextPosition(
          Offset(
            canvasWidth / 2,
            canvasHeight / 2,
          ),
        ),

        color: parseColor(strokeColor),

        fontSize: 32,
      );

      drawables.add(text);

      _select(id);

      _append('Text creat: $id');

      notifyListeners();

      return;
    }
  }

  // =========================================================
  // UPDATE
  // =========================================================

  void _updateDrawable(
    Drawable d,
    Map<String, dynamic> p,
  ) {
    if (d is RectangleDrawable) {
      d.rect = _safeRect(
        _doubleArg(p, 'x', d.rect.left),
        _doubleArg(p, 'y', d.rect.top, isX: false),
        _doubleArg(p, 'width', d.rect.width),
        _doubleArg(p, 'height', d.rect.height, isX: false),
        d.strokeWidth,
      );
    }

    _keepDrawableInsideCanvas(d);

    notifyListeners();
  }

  // =========================================================
  // HELPERS
  // =========================================================

  Drawable? _find(String? id) {
    if (id == null) return null;

    for (final d in drawables) {
      if (d.id == id) return d;
    }

    return null;
  }

  void _select(String id) {
    selectedId = id;

    for (final d in drawables) {
      d.selected = d.id == id;
    }

    notifyListeners();
  }

  String _guessColor(String text) {
    if (text.contains('red')) return 'red';
    if (text.contains('blue')) return 'blue';
    if (text.contains('green')) return 'green';
    if (text.contains('yellow')) return 'yellow';

    return 'black';
  }

  String _guessFillColor(String text) {
    if (text.contains('transparent')) {
      return 'transparent';
    }

    return _guessColor(text);
  }

  double _guessStrokeWidth(
    String text, {
    required double fallback,
  }) {
    final m = RegExp(r'(\d+)').firstMatch(text);

    return m == null
        ? fallback
        : double.tryParse(m.group(1)!) ?? fallback;
  }

  void cancelRequests() {
    _streamSubscription?.cancel();

    _httpClient?.close(force: true);

    _httpClient = HttpClient();

    _ioClient = IOClient(_httpClient!);

    _client = _ioClient;

    setLoading(false);
  }
}