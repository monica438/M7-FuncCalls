import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_data.dart';
import 'canvas_painter.dart';

class Layout extends StatefulWidget {
  const Layout({super.key, required this.title});

  final String title;

  @override
  State<Layout> createState() => _LayoutState();
}

class _LayoutState extends State<Layout> {
  final TextEditingController textController = TextEditingController();
  final ScrollController responseController = ScrollController();
  final random = Random();

  final placeholders = const [
    'Dibuja un círculo rojo en el centro',
    'Haz un cuadrado azul con contorno grueso',
    'Dibuja una línea verde en diagonal',
    'Escribe "Hola" en negro y grande',
    'Selecciona una figura y escribe: cámbiala a amarillo',
    'Selecciona una figura y escribe: hazla más grande',
  ];

  @override
  void dispose() {
    textController.dispose();
    responseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appData = Provider.of<AppData>(context);

    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(middle: Text(widget.title)),
      child: SafeArea(
        child: Stack(
          children: [
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      appData.canvasWidth = constraints.maxWidth;
                      appData.canvasHeight = constraints.maxHeight;

                      return GestureDetector(
                        onTapDown: (details) {
                          appData.selectShapeAtPosition(details.localPosition);
                        },
                        child: Container(
                          width: double.infinity,
                          height: double.infinity,
                          color: CupertinoColors.systemGrey5,
                          child: CustomPaint(
                            painter: CanvasPainter(
                              drawables: appData.drawables,
                              selectedIndex: appData.selectedShapeIndex,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Container(
                    color: CupertinoColors.white,
                    child: Column(
                      children: [
                        if (appData.selectedShape != null)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            color: CupertinoColors.systemBlue.withOpacity(0.12),
                            child: Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Figura seleccionada: escribe un prompt para modificarla.',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ),
                                CupertinoButton(
                                  padding: EdgeInsets.zero,
                                  minSize: 26,
                                  onPressed: appData.deleteSelectedShape,
                                  child: const Text(
                                    'Borrar',
                                    style: TextStyle(
                                      color: CupertinoColors.systemRed,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: CupertinoScrollbar(
                              controller: responseController,
                              child: SingleChildScrollView(
                                controller: responseController,
                                child: SizedBox(
                                  width: double.infinity,
                                  child: Text(
                                    appData.responseText,
                                    style: const TextStyle(fontSize: 15),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: CupertinoTextField(
                            controller: textController,
                            maxLines: 5,
                            minLines: 3,
                            placeholder: placeholders[random.nextInt(placeholders.length)],
                            enabled: !appData.isLoading,
                            padding: const EdgeInsets.all(10),
                            onSubmitted: (_) => _sendPrompt(appData),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: CupertinoButton.filled(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  onPressed: appData.isLoading ? null : () => _sendPrompt(appData),
                                  child: const Text('Enviar'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: CupertinoButton(
                                  color: CupertinoColors.systemGrey4,
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  onPressed: appData.isLoading ? appData.cancelRequests : null,
                                  child: const Text(
                                    'Cancelar',
                                    style: TextStyle(color: CupertinoColors.black),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (appData.isLoading)
              Positioned.fill(
                child: Container(
                  color: CupertinoColors.systemGrey.withOpacity(0.35),
                  child: const Center(child: CupertinoActivityIndicator(radius: 18)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _sendPrompt(AppData appData) {
    final prompt = textController.text.trim();
    if (prompt.isEmpty) return;
    appData.callWithCustomTools(userPrompt: prompt);
    textController.clear();
  }
}