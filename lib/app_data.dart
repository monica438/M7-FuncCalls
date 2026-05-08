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
  String _responseText = "Benvingut. Demana dibuixos com: 'dibuixa un cercle blau al centre', 'fes una línia diagonal vermella de gruix 5', 'posa el text Hola en negreta a la meitat' o 'selecciona rectangle1 i canvia el farcit a gradient radial groc blau'.";
  bool _isLoading = false;
  http.Client? _client;
  IOClient? _ioClient;
  HttpClient? _httpClient;
  StreamSubscription<String>? _streamSubscription;

  final List<Drawable> drawables = [];
  String? selectedId;
  int _nextId = 1;

  // Mida lògica del dibuix. El CustomPaint ocupa aquesta mida i així la IA pot raonar en px i %.
  double canvasWidth = 900;
  double canvasHeight = 600;

  String get responseText => _isLoading ? "Esperant ...\n\n$_responseText" : _responseText;
  bool get isLoading => _isLoading;

  AppData() {
    _httpClient = HttpClient();
    _ioClient = IOClient(_httpClient!);
    _client = _ioClient;
  }

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _append(String text) {
    _responseText = '$_responseText\n$text';
    notifyListeners();
  }

  String _newId(String prefix) => '$prefix${_nextId++}';

  String _arg(Map<String, dynamic> p, String key, [String fallback = '']) =>
      (p[key] ?? fallback).toString();

  double _doubleArg(Map<String, dynamic> p, String key, double fallback, {bool isX = true}) {
    if (!p.containsKey(key)) return fallback;
    return _coord(p[key], isX: isX, fallback: fallback);
  }

  double _numArg(Map<String, dynamic> p, String key, double fallback) {
    final v = p[key];
    if (v is num) return v.toDouble();
    final txt = v?.toString().replaceAll(',', '.').trim() ?? '';
    final match = RegExp(r'-?\d+(\.\d+)?').firstMatch(txt);
    return match == null ? fallback : double.tryParse(match.group(0)!) ?? fallback;
  }

  bool _boolArg(Map<String, dynamic> p, String key, bool fallback) {
    final v = p[key];
    if (v is bool) return v;
    final txt = v?.toString().toLowerCase() ?? '';
    if (['true', 'si', 'sí', 'yes', 'negreta', 'bold'].contains(txt)) return true;
    if (['false', 'no', 'normal'].contains(txt)) return false;
    return fallback;
  }

  double _coord(dynamic value, {required bool isX, required double fallback}) {
    final max = isX ? canvasWidth : canvasHeight;
    if (value is num) return value.toDouble();
    final text = value?.toString().toLowerCase().trim() ?? '';
    if (text.isEmpty) return fallback;
    if (text.contains('%')) {
      final n = _extractNumber(text, fallback: 0);
      return max * n / 100.0;
    }
    if (['centre', 'centro', 'center', 'meitat', 'mitad', 'half'].any(text.contains)) return max / 2;
    if (isX && ['esquerra', 'izquierda', 'left'].any(text.contains)) return 0;
    if (isX && ['dreta', 'derecha', 'right'].any(text.contains)) return max;
    if (!isX && ['dalt', 'arriba', 'top'].any(text.contains)) return 0;
    if (!isX && ['baix', 'abajo', 'bottom'].any(text.contains)) return max;
    if (text.contains('diagonal')) return isX ? canvasWidth : canvasHeight;
    return _extractNumber(text, fallback: fallback);
  }

  double _extractNumber(String text, {required double fallback}) {
    final match = RegExp(r'-?\d+(\.\d+)?').firstMatch(text.replaceAll(',', '.'));
    return match == null ? fallback : double.tryParse(match.group(0)!) ?? fallback;
  }

  Future<void> callWithCustomTools({required String userPrompt}) async {
    const apiUrl = 'http://localhost:11434/api/chat';
    setLoading(true);

    // IMPORTANT: Granite 3.3:2b is small and can confuse intents when tools are available
    // (for example: "borra el cercle" may produce draw_circle). For editing commands we
    // route deterministically BEFORE asking the model. We still execute everything through
    // _processFunctionCall so the app keeps the same function-call architecture.
    final deterministic = await _handleDeterministicIntent(userPrompt);
    if (deterministic) {
      setLoading(false);
      return;
    }

    final body = {
      "model": functionCallingModel,
      "stream": false,
      "messages": [
        {
          "role": "system",
          "content": """
Ets un assistent de dibuix per una app Flutter. Has de respondre amb tool_calls sempre que l'usuari demani crear, seleccionar, esborrar o modificar dibuixos/textos.
Model petit: usa arguments simples i explícits.
Mida del dibuix: ${canvasWidth.toInt()}x${canvasHeight.toInt()}.
Coordenades: accepta px o percentatges. centre/meitat = 50%. diagonal del quadre = línia de (0,0) a (100%,100%).
Figures disponibles: draw_line, draw_rectangle, draw_circle, draw_text, select_shape, delete_shape, update_shape, clear_canvas, list_shapes, canvas_info.
Per colors pots usar noms en català/castellà/anglès o hex: vermell, blau, verd, groc, negre, blanc, #ff00aa.
Si l'usuari demana gradient, posa gradientType linear o radial i gradientFrom/gradientTo.
Pots fer més d'una tool_call si cal.
"""
        },
        {"role": "user", "content": userPrompt}
      ],
      "tools": tools
    };

    try {
      final response = await _client!.post(
        Uri.parse(apiUrl),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(body),
      );

      if (response.statusCode != 200) {
        _append("Error Ollama: ${response.statusCode} ${response.body}");
        return;
      }

      final jsonResponse = jsonDecode(response.body);
      final message = jsonResponse['message'];
      final toolCalls = message?['tool_calls'];
      if (toolCalls is List && toolCalls.isNotEmpty) {
        for (final tc in toolCalls) {
          final cleanCall = cleanKeys(tc);
          if (cleanCall['function'] != null) {
            await _processFunctionCall(Map<String, dynamic>.from(cleanCall['function']));
          }
        }
      } else {
        final content = message?['content']?.toString() ?? '';
        final didFallback = await _fallbackLocalDrawing(userPrompt, content);
        if (!didFallback) {
          _append(content.isEmpty ? 'No he rebut cap tool_call. Prova: dibuixa un cercle blau al centre.' : content);
        }
      }
    } catch (e) {
      _append("Error durant la crida: $e");
    } finally {
      setLoading(false);
    }
  }

  dynamic cleanKeys(dynamic value) {
    if (value is Map<String, dynamic>) {
      final result = <String, dynamic>{};
      value.forEach((k, v) => result[k.trim()] = cleanKeys(v));
      return result;
    }
    if (value is Map) {
      final result = <String, dynamic>{};
      value.forEach((k, v) => result[k.toString().trim()] = cleanKeys(v));
      return result;
    }
    if (value is List) return value.map(cleanKeys).toList();
    return value;
  }

  Future<dynamic> fixJsonInStrings(dynamic data) async {
    if (data is Map<String, dynamic>) {
      final result = <String, dynamic>{};
      for (final entry in data.entries) {
        result[entry.key] = await fixJsonInStrings(entry.value);
      }
      return result;
    }
    if (data is List) return Future.wait(data.map(fixJsonInStrings));
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          return await fixJsonInStrings(jsonDecode(trimmed));
        } catch (_) {}
      }
    }
    return data;
  }

  Drawable? _find(String? id) {
    final wanted = (id == null || id.isEmpty) ? selectedId : id;
    if (wanted == null) return null;
    for (final d in drawables) {
      if (d.id == wanted) return d;
    }
    return null;
  }

  void _select(String id) {
    selectedId = id;
    for (final d in drawables) {
      d.selected = d.id == id;
    }
  }

  Future<void> _processFunctionCall(Map<String, dynamic> functionCall) async {
    final fixedJson = await fixJsonInStrings(functionCall);
    final name = fixedJson['name'].toString();
    final argsData = fixedJson['arguments'];
    final parameters = argsData is Map ? Map<String, dynamic>.from(argsData) : <String, dynamic>{};
    _append("▶ $name $parameters");

    try {
      switch (name) {
        case 'draw_line':
          final id = _arg(parameters, 'id', _newId('line'));
          final line = LineDrawable(
            id: id,
            start: Offset(_doubleArg(parameters, 'x1', 0, isX: true), _doubleArg(parameters, 'y1', 0, isX: false)),
            end: Offset(_doubleArg(parameters, 'x2', canvasWidth, isX: true), _doubleArg(parameters, 'y2', canvasHeight, isX: false)),
            strokeColor: parseColor(_arg(parameters, 'strokeColor', 'black')),
            strokeWidth: _numArg(parameters, 'strokeWidth', 2),
          );
          drawables.add(line);
          _select(id);
          _append('Línia dibuixada: $id.');
          break;
        case 'draw_rectangle':
          final id = _arg(parameters, 'id', _newId('rect'));
          final x = _doubleArg(parameters, 'x', 80, isX: true);
          final y = _doubleArg(parameters, 'y', 80, isX: false);
          final w = _doubleArg(parameters, 'width', 200, isX: true).abs();
          final h = _doubleArg(parameters, 'height', 120, isX: false).abs();
          final rect = RectangleDrawable(
            id: id,
            rect: Rect.fromLTWH(x, y, w, h),
            strokeColor: parseColor(_arg(parameters, 'strokeColor', 'black')),
            strokeWidth: _numArg(parameters, 'strokeWidth', 2),
            fillColor: parseColor(_arg(parameters, 'fillColor', 'transparent'), Colors.transparent),
            gradientType: parseGradientType(_arg(parameters, 'gradientType', 'none')),
            gradientFrom: parseColor(_arg(parameters, 'gradientFrom', 'white'), Colors.white),
            gradientTo: parseColor(_arg(parameters, 'gradientTo', 'blue'), Colors.blue),
          );
          drawables.add(rect);
          _select(id);
          _append('Rectangle dibuixat: $id.');
          break;
        case 'draw_circle':
          final id = _arg(parameters, 'id', _newId('circle'));
          final circle = CircleDrawable(
            id: id,
            center: Offset(_doubleArg(parameters, 'cx', canvasWidth / 2, isX: true), _doubleArg(parameters, 'cy', canvasHeight / 2, isX: false)),
            radius: _numArg(parameters, 'radius', 60).abs(),
            strokeColor: parseColor(_arg(parameters, 'strokeColor', 'black')),
            strokeWidth: _numArg(parameters, 'strokeWidth', 2),
            fillColor: parseColor(_arg(parameters, 'fillColor', 'transparent'), Colors.transparent),
            gradientType: parseGradientType(_arg(parameters, 'gradientType', 'none')),
            gradientFrom: parseColor(_arg(parameters, 'gradientFrom', 'white'), Colors.white),
            gradientTo: parseColor(_arg(parameters, 'gradientTo', 'blue'), Colors.blue),
          );
          drawables.add(circle);
          _select(id);
          _append('Cercle dibuixat: $id.');
          break;
        case 'draw_text':
          final id = _arg(parameters, 'id', _newId('text'));
          final text = TextDrawable(
            id: id,
            text: _arg(parameters, 'text', 'Text'),
            position: Offset(_doubleArg(parameters, 'x', canvasWidth / 2, isX: true), _doubleArg(parameters, 'y', canvasHeight / 2, isX: false)),
            color: parseColor(_arg(parameters, 'color', _arg(parameters, 'strokeColor', 'black'))),
            fontSize: _numArg(parameters, 'fontSize', 28),
            fontFamily: _arg(parameters, 'fontFamily', 'Arial'),
            bold: _boolArg(parameters, 'bold', false),
            italic: _boolArg(parameters, 'italic', false),
          );
          drawables.add(text);
          _select(id);
          _append('Text dibuixat: $id.');
          break;
        case 'select_shape':
          final id = _arg(parameters, 'id');
          if (_find(id) == null) throw 'No existeix cap element amb id $id';
          _select(id);
          _append('Seleccionat: $id.');
          break;
        case 'delete_shape':
          final id = _arg(parameters, 'id', selectedId ?? '');
          drawables.removeWhere((d) => d.id == id);
          if (selectedId == id) selectedId = null;
          _append('Element esborrat: $id.');
          break;
        case 'update_shape':
          final d = _find(_arg(parameters, 'id', selectedId ?? ''));
          if (d == null) throw 'No hi ha cap element seleccionat o amb aquest id.';
          _updateDrawable(d, parameters);
          _select(d.id);
          _append('Element actualitzat: ${d.id}.');
          break;
        case 'clear_canvas':
          drawables.clear();
          selectedId = null;
          _append('Dibuix esborrat.');
          break;
        case 'list_shapes':
          _append(_shapeList());
          break;
        case 'canvas_info':
          _append('Mida del dibuix: ${canvasWidth.toInt()}x${canvasHeight.toInt()} px. Centre: (${canvasWidth / 2}, ${canvasHeight / 2}). Diagonal: (0,0) → (${canvasWidth.toInt()},${canvasHeight.toInt()}). Percentatges: 50% equival a la meitat de cada eix.');
          break;
        default:
          _append('Funció desconeguda: $name');
      }
    } catch (e) {
      _append('Error executant $name: $e');
    }
    notifyListeners();
  }

  void _updateDrawable(Drawable d, Map<String, dynamic> p) {
    if (d is LineDrawable) {
      if (p.containsKey('x1')) d.start = Offset(_doubleArg(p, 'x1', d.start.dx, isX: true), d.start.dy);
      if (p.containsKey('y1')) d.start = Offset(d.start.dx, _doubleArg(p, 'y1', d.start.dy, isX: false));
      if (p.containsKey('x2')) d.end = Offset(_doubleArg(p, 'x2', d.end.dx, isX: true), d.end.dy);
      if (p.containsKey('y2')) d.end = Offset(d.end.dx, _doubleArg(p, 'y2', d.end.dy, isX: false));
      if (p.containsKey('strokeColor')) d.strokeColor = parseColor(_arg(p, 'strokeColor'), d.strokeColor);
      if (p.containsKey('strokeWidth')) d.strokeWidth = _numArg(p, 'strokeWidth', d.strokeWidth);
    } else if (d is RectangleDrawable) {
      final x = _doubleArg(p, 'x', d.rect.left, isX: true);
      final y = _doubleArg(p, 'y', d.rect.top, isX: false);
      final w = _doubleArg(p, 'width', d.rect.width, isX: true).abs();
      final h = _doubleArg(p, 'height', d.rect.height, isX: false).abs();
      d.rect = Rect.fromLTWH(x, y, w, h);
      if (p.containsKey('strokeColor')) d.strokeColor = parseColor(_arg(p, 'strokeColor'), d.strokeColor);
      if (p.containsKey('strokeWidth')) d.strokeWidth = _numArg(p, 'strokeWidth', d.strokeWidth);
      if (p.containsKey('fillColor')) d.fillColor = parseColor(_arg(p, 'fillColor'), d.fillColor);
      if (p.containsKey('gradientType')) d.gradientType = parseGradientType(_arg(p, 'gradientType'));
      if (p.containsKey('gradientFrom')) d.gradientFrom = parseColor(_arg(p, 'gradientFrom'), d.gradientFrom);
      if (p.containsKey('gradientTo')) d.gradientTo = parseColor(_arg(p, 'gradientTo'), d.gradientTo);
    } else if (d is CircleDrawable) {
      if (p.containsKey('cx')) d.center = Offset(_doubleArg(p, 'cx', d.center.dx, isX: true), d.center.dy);
      if (p.containsKey('cy')) d.center = Offset(d.center.dx, _doubleArg(p, 'cy', d.center.dy, isX: false));
      if (p.containsKey('x')) d.center = Offset(_doubleArg(p, 'x', d.center.dx, isX: true), d.center.dy);
      if (p.containsKey('y')) d.center = Offset(d.center.dx, _doubleArg(p, 'y', d.center.dy, isX: false));
      if (p.containsKey('radius')) d.radius = _numArg(p, 'radius', d.radius).abs();
      if (p.containsKey('width')) d.radius = math.max(1, _numArg(p, 'width', d.radius * 2).abs() / 2);
      if (p.containsKey('strokeColor')) d.strokeColor = parseColor(_arg(p, 'strokeColor'), d.strokeColor);
      if (p.containsKey('strokeWidth')) d.strokeWidth = _numArg(p, 'strokeWidth', d.strokeWidth);
      if (p.containsKey('fillColor')) d.fillColor = parseColor(_arg(p, 'fillColor'), d.fillColor);
      if (p.containsKey('gradientType')) d.gradientType = parseGradientType(_arg(p, 'gradientType'));
      if (p.containsKey('gradientFrom')) d.gradientFrom = parseColor(_arg(p, 'gradientFrom'), d.gradientFrom);
      if (p.containsKey('gradientTo')) d.gradientTo = parseColor(_arg(p, 'gradientTo'), d.gradientTo);
    } else if (d is TextDrawable) {
      if (p.containsKey('x')) d.position = Offset(_doubleArg(p, 'x', d.position.dx, isX: true), d.position.dy);
      if (p.containsKey('y')) d.position = Offset(d.position.dx, _doubleArg(p, 'y', d.position.dy, isX: false));
      if (p.containsKey('text')) d.text = _arg(p, 'text', d.text);
      if (p.containsKey('color')) d.color = parseColor(_arg(p, 'color'), d.color);
      if (p.containsKey('strokeColor')) d.color = parseColor(_arg(p, 'strokeColor'), d.color);
      if (p.containsKey('fontSize')) d.fontSize = _numArg(p, 'fontSize', d.fontSize);
      if (p.containsKey('fontFamily')) d.fontFamily = _arg(p, 'fontFamily', d.fontFamily);
      if (p.containsKey('bold')) d.bold = _boolArg(p, 'bold', d.bold);
      if (p.containsKey('italic')) d.italic = _boolArg(p, 'italic', d.italic);
    }
  }

  String _shapeList() {
    if (drawables.isEmpty) return 'No hi ha cap element al dibuix.';
    return drawables.map((d) => '${d.selected ? '✅' : '▫️'} ${jsonEncode(d.toJson())}').join('\n');
  }


  Future<bool> _fallbackLocalDrawing(String userPrompt, String modelContent) async {
    // Granite 3.3 2B a vegades contesta text normal en lloc de tool_calls.
    // Aquest fallback converteix ordres habituals en accions locals perquè l'app sempre pinti.
    final t = '$userPrompt $modelContent'.toLowerCase();
    if (t.trim().isEmpty) return false;

    final strokeColor = _guessColor(t, fallback: 'black');
    final fillColor = _guessFillColor(t);
    final strokeWidth = _guessStrokeWidth(t, fallback: 3);
    final gradientType = t.contains('radial') ? 'radial' : (t.contains('gradient') || t.contains('degradat') || t.contains('degradado') ? 'linear' : 'none');
    final gradientFrom = _firstGradientColor(t) ?? fillColor ?? strokeColor;
    final gradientTo = _secondGradientColor(t) ?? 'white';

    if (t.contains('esborra tot') || t.contains('borra todo') || t.contains('neteja') || t.contains('clear')) {
      await _processFunctionCall({'name': 'clear_canvas', 'arguments': {}});
      return true;
    }

    if (t.contains('llista') || t.contains('lista') || t.contains('list')) {
      await _processFunctionCall({'name': 'list_shapes', 'arguments': {}});
      return true;
    }

    if (t.contains('diagonal') && (t.contains('línia') || t.contains('linea') || t.contains('line'))) {
      await _processFunctionCall({'name': 'draw_line', 'arguments': {
        'x1': 0, 'y1': 0, 'x2': canvasWidth, 'y2': canvasHeight,
        'strokeColor': strokeColor, 'strokeWidth': strokeWidth,
      }});
      return true;
    }

    if (t.contains('text') || t.contains('escriu') || t.contains('escribe') || t.contains('posa el text')) {
      final txt = _extractQuotedText(userPrompt) ?? 'Text';
      await _processFunctionCall({'name': 'draw_text', 'arguments': {
        'text': txt,
        'x': _containsAny(t, ['centre','centro','center','meitat','mitad']) ? 'centre' : canvasWidth / 2,
        'y': _containsAny(t, ['centre','centro','center','meitat','mitad']) ? 'centre' : canvasHeight / 2,
        'color': strokeColor,
        'fontSize': _guessFontSize(t, fallback: 34),
        'fontFamily': _guessFontFamily(userPrompt),
        'bold': _containsAny(t, ['negreta','bold','negrita']),
        'italic': _containsAny(t, ['cursiva','italic','itàlica']),
      }});
      return true;
    }

    if (t.contains('cercle') || t.contains('circulo') || t.contains('círculo') || t.contains('circle')) {
      await _processFunctionCall({'name': 'draw_circle', 'arguments': {
        'cx': _guessX(t), 'cy': _guessY(t), 'radius': _guessRadius(t, fallback: 70),
        'strokeColor': strokeColor, 'strokeWidth': strokeWidth,
        'fillColor': fillColor ?? 'transparent',
        'gradientType': gradientType, 'gradientFrom': gradientFrom, 'gradientTo': gradientTo,
      }});
      return true;
    }

    if (t.contains('rectangle') || t.contains('quadre') || t.contains('cuadro') || t.contains('quadrat') || t.contains('square')) {
      final w = _guessSize(t, ['ample','ancho','width'], fallback: t.contains('petit') || t.contains('pequeño') ? 90 : 220, isX: true);
      final h = _guessSize(t, ['alt','alto','height'], fallback: t.contains('petit') || t.contains('pequeño') ? 90 : 140, isX: false);
      final xCenter = _guessX(t);
      final yCenter = _guessY(t);
      await _processFunctionCall({'name': 'draw_rectangle', 'arguments': {
        'x': xCenter - w / 2, 'y': yCenter - h / 2, 'width': w, 'height': h,
        'strokeColor': strokeColor, 'strokeWidth': strokeWidth,
        'fillColor': fillColor ?? 'transparent',
        'gradientType': gradientType, 'gradientFrom': gradientFrom, 'gradientTo': gradientTo,
      }});
      return true;
    }

    if (t.contains('línia') || t.contains('linea') || t.contains('línea') || t.contains('line')) {
      final horizontal = _containsAny(t, ['horitzontal','horizontal']);
      final vertical = _containsAny(t, ['vertical']);
      await _processFunctionCall({'name': 'draw_line', 'arguments': {
        'x1': vertical ? _guessX(t) : 0,
        'y1': horizontal ? _guessY(t) : 0,
        'x2': vertical ? _guessX(t) : canvasWidth,
        'y2': horizontal ? _guessY(t) : canvasHeight,
        'strokeColor': strokeColor, 'strokeWidth': strokeWidth,
      }});
      return true;
    }

    return false;
  }

  bool _containsAny(String text, List<String> words) => words.any(text.contains);

  String _guessColor(String text, {String fallback = 'black'}) {
    const colors = ['vermell','rojo','red','blau','azul','blue','verd','verde','green','groc','amarillo','yellow','negre','negro','black','blanc','blanco','white','taronja','naranja','orange','lila','morado','purple','rosa','pink','gris','gray','grey'];
    for (final c in colors) {
      if (text.contains(c)) return c;
    }
    final hex = RegExp(r'#[0-9a-fA-F]{6,8}').firstMatch(text);
    return hex?.group(0) ?? fallback;
  }

  String? _guessFillColor(String text) {
    if (_containsAny(text, ['sense farcit','sin relleno','transparent'])) return 'transparent';
    if (_containsAny(text, ['farcit','relleno','emplenat','fill','gradient','degradat','degradado'])) return _guessColor(text, fallback: 'blue');
    // Per a cercles/rectangles demanats com “cercle blau”, és més visible usar el color com a farcit.
    if (_containsAny(text, ['cercle','circulo','círculo','rectangle','quadre','cuadro','quadrat'])) return _guessColor(text, fallback: 'transparent');
    return null;
  }

  String? _firstGradientColor(String text) {
    final parts = text.split(RegExp(r'gradient|degradat|degradado'));
    if (parts.length < 2) return null;
    return _guessColor(parts.last, fallback: 'blue');
  }

  String? _secondGradientColor(String text) {
    const colors = ['vermell','rojo','red','blau','azul','blue','verd','verde','green','groc','amarillo','yellow','negre','negro','black','blanc','blanco','white','taronja','naranja','orange','lila','morado','purple','rosa','pink','gris','gray','grey'];
    final found = colors.where((c) => text.contains(c)).toList();
    return found.length >= 2 ? found[1] : null;
  }

  double _guessStrokeWidth(String text, {required double fallback}) {
    final m = RegExp(r'(gruix|grosor|contorn|borde|stroke)[^0-9]{0,10}(\d+(\.\d+)?)').firstMatch(text);
    return m == null ? fallback : double.tryParse(m.group(2)!) ?? fallback;
  }

  double _guessFontSize(String text, {required double fallback}) {
    final m = RegExp(r'(mida|tamany|tamaño|size)[^0-9]{0,10}(\d+(\.\d+)?)').firstMatch(text);
    return m == null ? fallback : double.tryParse(m.group(2)!) ?? fallback;
  }

  double _guessRadius(String text, {required double fallback}) {
    final m = RegExp(r'(radi|radio|radius)[^0-9]{0,10}(\d+(\.\d+)?)').firstMatch(text);
    return m == null ? fallback : double.tryParse(m.group(2)!) ?? fallback;
  }

  double _guessSize(String text, List<String> labels, {required double fallback, required bool isX}) {
    for (final label in labels) {
      final m = RegExp('$label[^0-9%]{0,10}(\\d+(\\.\\d+)?%?)').firstMatch(text);
      if (m != null) return _coord(m.group(1), isX: isX, fallback: fallback).abs();
    }
    return fallback;
  }

  double _guessX(String text) {
    final pct = RegExp(r'(\d+(\.\d+)?)%[^\n]*(ample|ancho|width|x)').firstMatch(text);
    if (pct != null) return canvasWidth * (double.tryParse(pct.group(1)!) ?? 50) / 100;
    if (_containsAny(text, ['dreta','derecha','right'])) return canvasWidth * 0.75;
    if (_containsAny(text, ['esquerra','izquierda','left'])) return canvasWidth * 0.25;
    return canvasWidth / 2;
  }

  double _guessY(String text) {
    final pct = RegExp(r'(\d+(\.\d+)?)%[^\n]*(alt|alto|height|y)').firstMatch(text);
    if (pct != null) return canvasHeight * (double.tryParse(pct.group(1)!) ?? 50) / 100;
    if (_containsAny(text, ['dalt','arriba','superior','top'])) return canvasHeight * 0.25;
    if (_containsAny(text, ['baix','abajo','inferior','bottom'])) return canvasHeight * 0.75;
    return canvasHeight / 2;
  }

  Future<bool> _handleDeterministicIntent(String userPrompt) async {
    final t = userPrompt.toLowerCase().trim();
    if (t.isEmpty) return false;

    // 1) Destructive / navigation / modification intents FIRST. Never allow these
    // to fall through to a create function, because this was the source of the bug.
    if (_isClearIntent(t)) {
      await _processFunctionCall({'name': 'clear_canvas', 'arguments': {}});
      return true;
    }

    if (_isListIntent(t)) {
      await _processFunctionCall({'name': 'list_shapes', 'arguments': {}});
      return true;
    }

    if (_isSelectIntent(t)) {
      final target = _findBestMatch(t);
      if (target == null) {
        _append('No he trobat cap figura per seleccionar. Digues "llista figures" per veure els IDs.');
        return true;
      }
      await _processFunctionCall({'name': 'select_shape', 'arguments': {'id': target.id}});
      return true;
    }

    if (_isDeleteIntent(t)) {
      final target = _findBestMatch(t);
      if (target == null) {
        _append('No he trobat cap figura per esborrar. Selecciona-la abans o digues el tipus/color.');
        return true;
      }
      await _processFunctionCall({'name': 'delete_shape', 'arguments': {'id': target.id}});
      return true;
    }

    if (_isUpdateIntent(t)) {
      final target = _findBestMatch(t) ?? _find(selectedId);
      if (target == null) {
        _append('No hi ha cap figura seleccionada per modificar. Primer selecciona una figura.');
        return true;
      }
      final args = _buildUpdateArgs(t, target);
      args['id'] = target.id;
      if (args.length <= 1) {
        _append('He detectat que vols modificar ${target.id}, però no he entès quina propietat. Exemple: "haz la línea de grosor 10", "mueve el círculo a la derecha", "cambia el rectángulo a rojo".');
        return true;
      }
      await _processFunctionCall({'name': 'update_shape', 'arguments': args});
      return true;
    }

    // 2) Creation intents. Also deterministic, because it is easier to debug in class
    // and keeps Granite only as a fallback for phrasing we did not cover.
    return _fallbackLocalDrawing(userPrompt, '');
  }

  bool _isClearIntent(String t) => _containsAny(t, ['esborra tot', 'borra todo', 'neteja', 'limpia', 'clear canvas', 'vacía', 'vacia']);
  bool _isListIntent(String t) => _containsAny(t, ['llista', 'lista', 'listado', 'list shapes', 'figures', 'formas', 'elementos']);
  bool _isSelectIntent(String t) => _containsAny(t, ['selecciona', 'seleccionar', 'select']);
  bool _isDeleteIntent(String t) => _containsAny(t, ['esborra', 'borra', 'elimina', 'delete', 'remove', 'quita']) && !_isClearIntent(t);
  bool _isUpdateIntent(String t) {
    if (_containsAny(t, ['canvia', 'cambia', 'modifica', 'actualiza', 'update', 'mou', 'mueve', 'move', 'desplaça', 'desplaza', 'redimensiona', 'resize', 'agranda', 'haz más grande', 'hazla más grande', 'hazlo más grande', 'achica', 'haz más pequeño', 'hazlo más pequeño'])) return true;
    if (_containsAny(t, ['gruix', 'grosor', 'borde', 'contorn', 'stroke']) && !_containsAny(t, ['dibuixa', 'dibuja', 'crea', 'fes ', 'haz '])) return true;
    return false;
  }

  Drawable? _findBestMatch(String t) {
    // Explicit id wins: circle1, rect2, line3, text4...
    final idMatch = RegExp(r'\b(line\d+|rect\d+|circle\d+|text\d+)\b').firstMatch(t);
    if (idMatch != null) {
      final id = idMatch.group(1)!;
      for (final d in drawables.reversed) {
        if (d.id.toLowerCase() == id) return d;
      }
    }

    Iterable<Drawable> candidates = drawables.reversed;
    if (_containsAny(t, ['cercle', 'círculo', 'circulo', 'circle'])) candidates = candidates.whereType<CircleDrawable>();
    if (_containsAny(t, ['rectangle', 'rectángulo', 'rectangulo', 'quadre', 'cuadro', 'quadrat', 'square'])) candidates = candidates.whereType<RectangleDrawable>();
    if (_containsAny(t, ['línia', 'linea', 'línea', 'line'])) candidates = candidates.whereType<LineDrawable>();
    if (_containsAny(t, ['text', 'texto', 'lletra', 'palabra'])) candidates = candidates.whereType<TextDrawable>();

    final colorName = _mentionedColor(t);
    if (colorName != null) {
      final wanted = parseColor(colorName);
      candidates = candidates.where((d) => _drawableHasColor(d, wanted));
    }

    for (final d in candidates) {
      if (d.selected) return d;
    }
    return candidates.isNotEmpty ? candidates.first : (selectedId == null ? null : _find(selectedId));
  }

  bool _drawableHasColor(Drawable d, Color c) {
    if (d is LineDrawable) return d.strokeColor.value == c.value;
    if (d is RectangleDrawable) return d.strokeColor.value == c.value || d.fillColor.value == c.value;
    if (d is CircleDrawable) return d.strokeColor.value == c.value || d.fillColor.value == c.value;
    if (d is TextDrawable) return d.color.value == c.value;
    return false;
  }

  Map<String, dynamic> _buildUpdateArgs(String t, Drawable d) {
    final args = <String, dynamic>{};

    // Color: default to fill for closed polygons, stroke for lines, text color for text.
    final color = _mentionedColor(t);
    if (color != null && !_containsAny(t, ['grosor', 'gruix', 'borde', 'contorn'])) {
      if (d is LineDrawable) args['strokeColor'] = color;
      else if (d is TextDrawable) args['color'] = color;
      else if (_containsAny(t, ['borde', 'contorn', 'stroke', 'línea', 'linea'])) args['strokeColor'] = color;
      else args['fillColor'] = color;
    }

    // Stroke width / border width.
    final sw = _extractAfterLabels(t, ['gruix', 'grosor', 'borde', 'contorn', 'stroke']);
    if (sw != null) args['strokeWidth'] = sw;

    // Movement / positioning.
    final move = _extractAfterLabels(t, ['mueve', 'mou', 'move', 'desplaza', 'desplaça']);
    if (_containsAny(t, ['centre', 'centro', 'center', 'meitat', 'mitad'])) {
      if (d is CircleDrawable) { args['cx'] = canvasWidth / 2; args['cy'] = canvasHeight / 2; }
      else if (d is RectangleDrawable) { args['x'] = canvasWidth / 2 - d.rect.width / 2; args['y'] = canvasHeight / 2 - d.rect.height / 2; }
      else if (d is LineDrawable) {
        final dx = canvasWidth / 2 - (d.start.dx + d.end.dx) / 2;
        final dy = canvasHeight / 2 - (d.start.dy + d.end.dy) / 2;
        args['x1'] = d.start.dx + dx; args['y1'] = d.start.dy + dy; args['x2'] = d.end.dx + dx; args['y2'] = d.end.dy + dy;
      } else if (d is TextDrawable) { args['x'] = canvasWidth / 2; args['y'] = canvasHeight / 2; }
    } else if (_containsAny(t, ['derecha', 'dreta', 'right', 'izquierda', 'esquerra', 'left', 'arriba', 'dalt', 'top', 'abajo', 'baix', 'bottom'])) {
      final step = move ?? _extractNumber(t, fallback: 50);
      final dx = _containsAny(t, ['derecha', 'dreta', 'right']) ? step : (_containsAny(t, ['izquierda', 'esquerra', 'left']) ? -step : 0.0);
      final dy = _containsAny(t, ['abajo', 'baix', 'bottom']) ? step : (_containsAny(t, ['arriba', 'dalt', 'top']) ? -step : 0.0);
      if (d is CircleDrawable) { args['cx'] = d.center.dx + dx; args['cy'] = d.center.dy + dy; }
      else if (d is RectangleDrawable) { args['x'] = d.rect.left + dx; args['y'] = d.rect.top + dy; }
      else if (d is LineDrawable) { args['x1'] = d.start.dx + dx; args['y1'] = d.start.dy + dy; args['x2'] = d.end.dx + dx; args['y2'] = d.end.dy + dy; }
      else if (d is TextDrawable) { args['x'] = d.position.dx + dx; args['y'] = d.position.dy + dy; }
    }

    // Resize. For lines, this changes endpoints, NOT color.
    if (_containsAny(t, ['redimensiona', 'resize', 'agranda', 'más grande', 'mes gran', 'més gran', 'achica', 'más pequeño', 'mas pequeño', 'més petit', 'mes petit', 'pequeño'])) {
      final factor = _containsAny(t, ['achica', 'pequeño', 'petit']) ? 0.75 : 1.5;
      final explicit = _extractAfterLabels(t, ['radio', 'radi', 'radius', 'tamaño', 'tamany', 'mida', 'size']);
      if (d is CircleDrawable) args['radius'] = explicit ?? (d.radius * factor);
      else if (d is RectangleDrawable) {
        final newW = explicit ?? d.rect.width * factor;
        final newH = explicit ?? d.rect.height * factor;
        args['width'] = newW; args['height'] = newH;
        args['x'] = d.rect.center.dx - newW / 2; args['y'] = d.rect.center.dy - newH / 2;
      } else if (d is LineDrawable) {
        final center = Offset((d.start.dx + d.end.dx) / 2, (d.start.dy + d.end.dy) / 2);
        final scale = explicit == null ? factor : explicit / (d.end - d.start).distance;
        final v1 = d.start - center;
        final v2 = d.end - center;
        args['x1'] = center.dx + v1.dx * scale; args['y1'] = center.dy + v1.dy * scale;
        args['x2'] = center.dx + v2.dx * scale; args['y2'] = center.dy + v2.dy * scale;
      } else if (d is TextDrawable) args['fontSize'] = explicit ?? (d.fontSize * factor);
    }

    // Text style.
    if (d is TextDrawable) {
      final fs = _extractAfterLabels(t, ['mida', 'tamany', 'tamaño', 'size']);
      if (fs != null) args['fontSize'] = fs;
      if (_containsAny(t, ['negreta', 'negrita', 'bold'])) args['bold'] = true;
      if (_containsAny(t, ['normal'])) { args['bold'] = false; args['italic'] = false; }
      if (_containsAny(t, ['cursiva', 'italic', 'itàlica'])) args['italic'] = true;
    }

    return args;
  }

  double? _extractAfterLabels(String text, List<String> labels) {
    for (final label in labels) {
      final m = RegExp('$label[^0-9]{0,20}(\\d+(\\.\\d+)?)').firstMatch(text);
      if (m != null) return double.tryParse(m.group(1)!);
    }
    return null;
  }

  String? _mentionedColor(String text) {
    const colors = ['vermell','rojo','red','blau','azul','blue','verd','verde','green','groc','amarillo','yellow','negre','negro','black','blanc','blanco','white','taronja','naranja','orange','lila','morado','purple','rosa','pink','gris','gray','grey'];
    for (final c in colors) {
      if (text.contains(c)) return c;
    }
    final hex = RegExp(r'#[0-9a-fA-F]{6,8}').firstMatch(text);
    return hex?.group(0);
  }

  String? _extractQuotedText(String text) {
    final m = RegExp("\"([^\"]+)\"|“([^”]+)”|'([^']+)'").firstMatch(text);
    return m?.group(1) ?? m?.group(2) ?? m?.group(3);
  }

  String _guessFontFamily(String text) {
    final m = RegExp(r'(font|fuente|tipografia|tipografía)\s+([A-Za-z0-9 _-]+)').firstMatch(text);
    return m?.group(2)?.trim() ?? 'Arial';
  }

  void cancelRequests() {
    _streamSubscription?.cancel();
    _httpClient?.close(force: true);
    _httpClient = HttpClient();
    _ioClient = IOClient(_httpClient!);
    _client = _ioClient;
    _append('Petició cancel·lada.');
    setLoading(false);
  }
}