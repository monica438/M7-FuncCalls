import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'constants.dart';
import 'drawable.dart';

const functionCallingModel = 'granite3.3:2b';

class AppData extends ChangeNotifier {
  String _responseText = 'Listo. Escribe un prompt para dibujar o selecciona una figura y pide cambios.';
  bool _isLoading = false;

  http.Client? _client;
  IOClient? _ioClient;
  HttpClient? _httpClient;
  StreamSubscription<String>? _streamSubscription;

  double canvasWidth = 800;
  double canvasHeight = 600;

  final List<Drawable> drawables = [];
  int? _selectedIndex;

  String get responseText => _isLoading ? 'Procesando...' : _responseText;
  bool get isLoading => _isLoading;
  int? get selectedShapeIndex => _selectedIndex;
  Drawable? get selectedShape =>
      _selectedIndex != null && _selectedIndex! >= 0 && _selectedIndex! < drawables.length
          ? drawables[_selectedIndex!]
          : null;

  AppData() {
    _httpClient = HttpClient();
    _ioClient = IOClient(_httpClient!);
    _client = _ioClient;
  }

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _log(String msg) {
    _responseText = msg;
    notifyListeners();
  }

  void addDrawable(Drawable drawable) {
    drawables.add(drawable);
    _selectedIndex = drawables.length - 1;
    notifyListeners();
  }

  void selectShape(int index) {
    if (index >= 0 && index < drawables.length) {
      _selectedIndex = index;
      _log('Figura ${index + 1} seleccionada. Ahora puedes escribir un prompt para modificarla.');
    }
  }

  void deselectShape() {
    _selectedIndex = null;
    _log('Sin figura seleccionada.');
  }

  void selectLast() {
    if (drawables.isNotEmpty) {
      _selectedIndex = drawables.length - 1;
      _log('Seleccionada la última figura.');
    }
  }

  void selectShapeAtPosition(Offset position) {
    for (int i = drawables.length - 1; i >= 0; i--) {
      if (drawables[i].contains(position)) {
        selectShape(i);
        return;
      }
    }
    deselectShape();
  }

  void deleteSelectedShape() {
    if (_selectedIndex == null || _selectedIndex! >= drawables.length) return;
    drawables.removeAt(_selectedIndex!);
    _selectedIndex = null;
    _log('Figura seleccionada borrada.');
  }

  void modifySelected({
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
    if (_selectedIndex == null || _selectedIndex! >= drawables.length) {
      _log('No hay ninguna figura seleccionada. Haz click en una figura o pide “selecciona la última”.');
      return;
    }

    drawables[_selectedIndex!] = drawables[_selectedIndex!].copyWithPrompt(
      color: color,
      strokeColor: strokeColor,
      strokeWidth: strokeWidth,
      scale: scale,
      moveTo: moveTo,
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      gradientColors: gradientColors,
    );
    _log('Figura seleccionada modificada.');
  }

  void cancelRequests() {
    _streamSubscription?.cancel();
    _httpClient?.close(force: true);
    _httpClient = HttpClient();
    _ioClient = IOClient(_httpClient!);
    _client = _ioClient;
    setLoading(false);
    _log('Petición cancelada.');
  }

  Future<void> callWithCustomTools({required String userPrompt}) async {
    final prompt = userPrompt.trim();
    if (prompt.isEmpty) return;

    setLoading(true);

    final selectedInfo = selectedShape == null
        ? 'No selected shape.'
        : 'There is a selected shape at index $_selectedIndex. If the user asks to change/modify/recolor/move/resize/delete, call modify_selected or delete_selected.';

    final systemPrompt = '''
You are controlling a Flutter drawing canvas with tool calls only.
Canvas width: $canvasWidth. Canvas height: $canvasHeight.
$selectedInfo
Important rules:
- If user requests a color, pass it in the color argument, not as text.
- Circles and rectangles are filled by default.
- Use Spanish/Catalan color words if the user uses them.
- If a shape is selected and the prompt asks to change it, use modify_selected instead of drawing a new one.
- Understand relative positions: center/mitad = canvas center, left/right/top/bottom using the canvas size.
''';

    try {
      final response = await _client!
          .post(
            Uri.parse('http://localhost:11434/api/chat'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': functionCallingModel,
              'stream': false,
              'messages': [
                {'role': 'system', 'content': systemPrompt},
                {'role': 'user', 'content': prompt},
              ],
              'tools': tools,
            }),
          )
          .timeout(const Duration(seconds: 30));

      bool usedTools = false;
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final toolCalls = decoded['message']?['tool_calls'];
        if (toolCalls is List && toolCalls.isNotEmpty) {
          usedTools = true;
          for (final call in toolCalls) {
            final fn = call['function'];
            if (fn is Map<String, dynamic>) {
              await _processFunctionCall(fn);
            }
          }
        }
      }

      if (!usedTools) {
        _applyLocalPrompt(prompt);
      }
    } catch (_) {
      _applyLocalPrompt(prompt);
    } finally {
      setLoading(false);
    }
  }

  Future<void> _processFunctionCall(Map<String, dynamic> functionCall) async {
    final name = functionCall['name']?.toString() ?? '';
    dynamic args = functionCall['arguments'];
    if (args is String) {
      try {
        args = jsonDecode(args);
      } catch (_) {
        args = <String, dynamic>{};
      }
    }
    final p = args is Map<String, dynamic> ? args : <String, dynamic>{};

    switch (name) {
      case 'draw_circle':
        _drawCircle(p);
        break;
      case 'draw_rectangle':
        _drawRectangle(p);
        break;
      case 'draw_line':
        _drawLine(p);
        break;
      case 'draw_text':
        _drawText(p);
        break;
      case 'modify_selected':
        _modifyFromArgs(p);
        break;
      case 'delete_selected':
        deleteSelectedShape();
        break;
      case 'select_last':
        selectLast();
        break;
      default:
        _log('La IA no devolvió una función válida. He intentado interpretarlo localmente.');
    }
  }

  void _drawCircle(Map<String, dynamic> p) {
    final center = Offset(
      _num(p['x'], canvasWidth / 2),
      _num(p['y'], canvasHeight / 2),
    );
    addDrawable(Circle(
      center: center,
      radius: max(1, _num(p['radius'], 50)),
      color: parseColor(p['color'], fallback: Colors.red),
      strokeColor: parseColor(p['strokeColor'], fallback: Colors.black),
      strokeWidth: _num(p['strokeWidth'], 2),
      gradientColors: parseGradientColors(p['gradientColors']),
    ));
    _log('Círculo dibujado.');
  }

  void _drawRectangle(Map<String, dynamic> p) {
    final x1 = _num(p['topLeftX'], canvasWidth * 0.25);
    final y1 = _num(p['topLeftY'], canvasHeight * 0.25);
    final x2 = _num(p['bottomRightX'], canvasWidth * 0.75);
    final y2 = _num(p['bottomRightY'], canvasHeight * 0.75);
    addDrawable(Rectangle(
      topLeft: Offset(x1, y1),
      bottomRight: Offset(x2, y2),
      color: parseColor(p['color'], fallback: Colors.green),
      strokeColor: parseColor(p['strokeColor'], fallback: Colors.black),
      strokeWidth: _num(p['strokeWidth'], 2),
      gradientColors: parseGradientColors(p['gradientColors']),
    ));
    _log('Rectángulo/cuadrado dibujado.');
  }

  void _drawLine(Map<String, dynamic> p) {
    addDrawable(Line(
      start: Offset(_num(p['startX'], 30), _num(p['startY'], 30)),
      end: Offset(_num(p['endX'], canvasWidth - 30), _num(p['endY'], canvasHeight - 30)),
      color: parseColor(p['color'], fallback: Colors.black),
      strokeWidth: _num(p['strokeWidth'], 3),
    ));
    _log('Línea dibujada.');
  }

  void _drawText(Map<String, dynamic> p) {
    addDrawable(TextElement(
      text: p['text']?.toString() ?? 'Texto',
      position: Offset(_num(p['x'], canvasWidth / 2), _num(p['y'], canvasHeight / 2)),
      color: parseColor(p['color'], fallback: Colors.black),
      fontSize: _num(p['fontSize'], 24),
      fontWeight: parseFontWeight(p['fontWeight']),
      fontStyle: parseFontStyle(p['fontStyle']),
    ));
    _log('Texto dibujado.');
  }

  void _modifyFromArgs(Map<String, dynamic> p) {
    final hasX = p.containsKey('x');
    final hasY = p.containsKey('y');
    modifySelected(
      color: p.containsKey('color') ? parseColor(p['color']) : null,
      strokeColor: p.containsKey('strokeColor') ? parseColor(p['strokeColor']) : null,
      strokeWidth: p.containsKey('strokeWidth') ? _num(p['strokeWidth'], 2) : null,
      scale: p.containsKey('scale') ? _num(p['scale'], 1) : null,
      moveTo: hasX || hasY
          ? Offset(_num(p['x'], canvasWidth / 2), _num(p['y'], canvasHeight / 2))
          : null,
      fontSize: p.containsKey('fontSize') ? _num(p['fontSize'], 24) : null,
      fontWeight: p.containsKey('fontWeight') ? parseFontWeight(p['fontWeight']) : null,
      fontStyle: p.containsKey('fontStyle') ? parseFontStyle(p['fontStyle']) : null,
      gradientColors: p.containsKey('gradientColors') ? parseGradientColors(p['gradientColors']) : null,
    );
  }

  void _applyLocalPrompt(String raw) {
    final text = raw.toLowerCase();
    final color = _colorFromPrompt(text);
    final gradient = _gradientFromPrompt(text);
    final strokeWidth = _strokeWidthFromPrompt(text);
    final scale = _scaleFromPrompt(text);
    final pos = _positionFromPrompt(text);

    if (text.contains('borra') || text.contains('elimina') || text.contains('delete') || text.contains('esborra')) {
      deleteSelectedShape();
      return;
    }

    final wantsModify = selectedShape != null &&
        (text.contains('cambia') || text.contains('canvia') || text.contains('modifica') || text.contains('hazlo') || text.contains('fes-lo') || text.contains('ponlo') || text.contains('posa') || text.contains('mueve') || text.contains('mou') || text.contains('agranda') || text.contains('reduce'));

    if (wantsModify) {
      modifySelected(
        color: color,
        strokeWidth: strokeWidth,
        scale: scale,
        moveTo: pos,
        fontWeight: text.contains('negr') || text.contains('bold') ? FontWeight.bold : null,
        fontStyle: text.contains('cursiv') || text.contains('italic') ? FontStyle.italic : null,
        gradientColors: gradient,
      );
      return;
    }

    if (text.contains('texto') || text.contains('escribe') || text.contains('text') || text.contains('escriu')) {
      final quoted = RegExp(r'["“](.*?)["”]').firstMatch(raw)?.group(1) ?? 'Texto';
      addDrawable(TextElement(
        text: quoted,
        position: pos ?? Offset(canvasWidth / 2, canvasHeight / 2),
        color: color ?? Colors.black,
        fontSize: text.contains('grande') || text.contains('gran') ? 36 : 24,
        fontWeight: text.contains('negr') || text.contains('bold') ? FontWeight.bold : FontWeight.normal,
        fontStyle: text.contains('cursiv') || text.contains('italic') ? FontStyle.italic : FontStyle.normal,
      ));
      _log('Texto dibujado con intérprete local.');
      return;
    }

    if (text.contains('line') || text.contains('línia') || text.contains('linea')) {
      addDrawable(Line(
        start: Offset(40, 40),
        end: Offset(canvasWidth - 40, canvasHeight - 40),
        color: color ?? Colors.black,
        strokeWidth: strokeWidth ?? 3,
      ));
      _log('Línea dibujada con intérprete local.');
      return;
    }

    if (text.contains('rect') || text.contains('cuadr') || text.contains('quadre') || text.contains('quadrat')) {
      final size = text.contains('cuadr') || text.contains('quadrat') || text.contains('quadre') ? 150.0 : 220.0;
      final center = pos ?? Offset(canvasWidth / 2, canvasHeight / 2);
      addDrawable(Rectangle(
        topLeft: Offset(center.dx - size / 2, center.dy - size / 2),
        bottomRight: Offset(center.dx + size / 2, center.dy + size / 2),
        color: color ?? Colors.green,
        strokeWidth: strokeWidth ?? 2,
        gradientColors: gradient,
      ));
      _log('Rectángulo/cuadrado dibujado con intérprete local.');
      return;
    }

    if (text.contains('cercle') || text.contains('circulo') || text.contains('círculo') || text.contains('circle')) {
      addDrawable(Circle(
        center: pos ?? Offset(canvasWidth / 2, canvasHeight / 2),
        radius: _radiusFromPrompt(text) ?? 60,
        color: color ?? Colors.red,
        strokeWidth: strokeWidth ?? 2,
        gradientColors: gradient,
      ));
      _log('Círculo dibujado con intérprete local.');
      return;
    }

    _log('No he entendido el prompt. Prueba: “dibuja un círculo rojo en el centro” o selecciona una figura y escribe “cámbiala a azul”.');
  }

  double _num(dynamic value, double fallback) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.replaceAll(',', '.')) ?? fallback;
    return fallback;
  }

  Color parseColor(dynamic value, {Color fallback = Colors.black}) {
    if (value == null) return fallback;
    final s = value.toString().toLowerCase().trim();
    final named = <String, Color>{
      'red': Colors.red, 'rojo': Colors.red, 'vermell': Colors.red, 'vermella': Colors.red,
      'blue': Colors.blue, 'azul': Colors.blue, 'blau': Colors.blue, 'blava': Colors.blue,
      'green': Colors.green, 'verde': Colors.green, 'verd': Colors.green, 'verda': Colors.green,
      'yellow': Colors.yellow, 'amarillo': Colors.yellow, 'amarilla': Colors.yellow, 'groc': Colors.yellow, 'groga': Colors.yellow,
      'black': Colors.black, 'negro': Colors.black, 'negra': Colors.black, 'negre': Colors.black,
      'white': Colors.white, 'blanco': Colors.white, 'blanca': Colors.white,
      'orange': Colors.orange, 'naranja': Colors.orange, 'taronja': Colors.orange,
      'purple': Colors.purple, 'morado': Colors.purple, 'lila': Colors.purple, 'violeta': Colors.purple,
      'pink': Colors.pink, 'rosa': Colors.pink,
      'brown': Colors.brown, 'marron': Colors.brown, 'marrón': Colors.brown,
      'grey': Colors.grey, 'gray': Colors.grey, 'gris': Colors.grey,
    };
    if (named.containsKey(s)) return named[s]!;
    if (s.startsWith('#')) {
      final hex = s.substring(1);
      final parsed = int.tryParse(hex.length == 6 ? 'ff$hex' : hex, radix: 16);
      if (parsed != null) return Color(parsed);
    }
    return fallback;
  }

  Color? _colorFromPrompt(String text) {
    for (final word in ['rojo','vermell','red','azul','blau','blue','verde','verd','green','amarillo','groc','yellow','negro','negre','black','blanco','white','naranja','taronja','orange','morado','lila','purple','rosa','pink','marrón','marron','brown','gris','grey','gray']) {
      if (text.contains(word)) return parseColor(word);
    }
    return null;
  }

  List<Color>? parseGradientColors(dynamic value) {
    if (value is List) {
      final colors = value.map((e) => parseColor(e)).toList();
      return colors.length >= 2 ? colors : null;
    }
    return null;
  }

  List<Color>? _gradientFromPrompt(String text) {
    if (!text.contains('gradient') && !text.contains('degrad')) return null;
    final found = <Color>[];
    for (final word in ['rojo','azul','verde','amarillo','naranja','morado','rosa','negro','blanco','vermell','blau','verd','groc','taronja']) {
      if (text.contains(word)) found.add(parseColor(word));
    }
    return found.length >= 2 ? found : [Colors.red, Colors.yellow];
  }

  double? _strokeWidthFromPrompt(String text) {
    final match = RegExp(r'(grosor|gruix|contorno|stroke|l[ií]nea)\D*(\d+(?:[\.,]\d+)?)').firstMatch(text);
    if (match != null) return double.tryParse(match.group(2)!.replaceAll(',', '.'));
    if (text.contains('grues')) return 8;
    if (text.contains('fino') || text.contains('fi')) return 1;
    return null;
  }

  double? _radiusFromPrompt(String text) {
    final match = RegExp(r'(radio|radi)\D*(\d+(?:[\.,]\d+)?)').firstMatch(text);
    if (match != null) return double.tryParse(match.group(2)!.replaceAll(',', '.'));
    return null;
  }

  double? _scaleFromPrompt(String text) {
    if (text.contains('doble') || text.contains('duplica')) return 2;
    if (text.contains('mitad') || text.contains('meitat')) return 0.5;
    if (text.contains('grande') || text.contains('gran') || text.contains('agranda')) return 1.4;
    if (text.contains('peque') || text.contains('petit') || text.contains('reduce')) return 0.7;
    return null;
  }

  Offset? _positionFromPrompt(String text) {
    if (text.contains('centro') || text.contains('centre') || text.contains('mitad') || text.contains('meitat')) {
      return Offset(canvasWidth / 2, canvasHeight / 2);
    }
    if (text.contains('izquierda') || text.contains('esquerra')) return Offset(canvasWidth * 0.2, canvasHeight / 2);
    if (text.contains('derecha') || text.contains('dreta')) return Offset(canvasWidth * 0.8, canvasHeight / 2);
    if (text.contains('arriba') || text.contains('dalt')) return Offset(canvasWidth / 2, canvasHeight * 0.2);
    if (text.contains('abajo') || text.contains('baix')) return Offset(canvasWidth / 2, canvasHeight * 0.8);
    final pair = RegExp(r'(\d+(?:[\.,]\d+)?)\s*[, ]\s*(\d+(?:[\.,]\d+)?)').firstMatch(text);
    if (pair != null) {
      return Offset(
        double.parse(pair.group(1)!.replaceAll(',', '.')),
        double.parse(pair.group(2)!.replaceAll(',', '.')),
      );
    }
    return null;
  }

  FontWeight parseFontWeight(dynamic value) {
    final s = value?.toString().toLowerCase() ?? '';
    return s.contains('bold') || s.contains('negr') ? FontWeight.bold : FontWeight.normal;
  }

  FontStyle parseFontStyle(dynamic value) {
    final s = value?.toString().toLowerCase() ?? '';
    return s.contains('italic') || s.contains('cursiv') ? FontStyle.italic : FontStyle.normal;
  }
}