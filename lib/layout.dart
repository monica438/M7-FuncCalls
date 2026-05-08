import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Colors, CustomPaint, LinearProgressIndicator, Size, Container, Border, BoxDecoration;
import 'package:flutter_cupertino_desktop_kit/cdk.dart';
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
  final ScrollController scrollController = ScrollController();

  @override
  Widget build(BuildContext context) {
    final appData = Provider.of<AppData>(context);

    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(middle: Text(widget.title)),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Container(
                color: CupertinoColors.systemGrey6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'Canvas ${appData.canvasWidth.toInt()}x${appData.canvasHeight.toInt()} · seleccionat: ${appData.selectedId ?? 'cap'}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Container(
                          width: appData.canvasWidth,
                          height: appData.canvasHeight,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: Colors.black12),
                          ),
                          child: CustomPaint(
                            size: Size(appData.canvasWidth, appData.canvasHeight),
                            painter: CanvasPainter(drawables: appData.drawables),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 105, child: _shapeStrip(appData)),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  if (appData.isLoading) const LinearProgressIndicator(),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: CupertinoScrollbar(
                        controller: scrollController,
                        child: SingleChildScrollView(
                          controller: scrollController,
                          child: SizedBox(
                            width: double.infinity,
                            child: Text(appData.responseText, style: const TextStyle(fontSize: 14)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: CDKFieldText(
                      maxLines: 4,
                      controller: textController,
                      placeholder: 'Ex: dibuixa un cercle blau al centre amb contorn vermell de gruix 6',
                      enabled: !appData.isLoading,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Row(
                      children: [
                        Expanded(
                          child: CDKButton(
                            style: CDKButtonStyle.action,
                            onPressed: appData.isLoading
                                ? null
                                : () {
                                    appData.callWithCustomTools(userPrompt: textController.text);
                                    textController.clear();
                                  },
                            child: const Text('Enviar'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: CDKButton(
                            onPressed: appData.isLoading ? () => appData.cancelRequests() : null,
                            child: const Text('Cancel·lar'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _shapeStrip(AppData appData) {
    if (appData.drawables.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('Encara no hi ha figures. Prova: “dibuixa una línia diagonal blava”.'),
      );
    }
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      itemCount: appData.drawables.length,
      itemBuilder: (_, index) {
        final d = appData.drawables[index];
        final data = d.toJson();
        return Container(
          width: 210,
          margin: const EdgeInsets.fromLTRB(12, 8, 0, 8),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: d.selected ? CupertinoColors.systemYellow.withOpacity(0.25) : Colors.white,
            border: Border.all(color: Colors.black12),
          ),
          child: Text('${data['id']}\n${data['type']}\n${data.toString()}', maxLines: 5, overflow: TextOverflow.ellipsis),
        );
      },
    );
  }
}