import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import 'rich_body_common.dart';
export 'rich_body_common.dart';

@JS('masteryRich.setup')
external void _setup(
  web.HTMLElement element,
  JSString html,
  JSFunction callback,
);
@JS('masteryRich.insert')
external void _insert(web.HTMLElement element, JSString key);
@JS('masteryRich.preview')
external void _preview(web.HTMLElement element, JSString html);
@JS('masteryRich.disposePreview')
external void _disposePreview(web.HTMLElement element);

const richBodySupported = true;

class RichBodyEditor extends StatefulWidget {
  const RichBodyEditor({super.key, required this.controller});
  final RichBodyController controller;
  @override
  State<RichBodyEditor> createState() => _RichBodyEditorState();
}

class _RichBodyEditorState extends State<RichBodyEditor> {
  web.HTMLElement? _element;
  @override
  void dispose() {
    widget.controller.insertAction = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 440,
    child: HtmlElementView.fromTagName(
      tagName: 'div',
      onElementCreated: (element) {
        final node = element as web.HTMLElement;
        _element = node;
        _setup(
          node,
          widget.controller.html.toJS,
          ((JSString value) {
            widget.controller.update(value.toDart);
          }).toJS,
        );
        widget.controller.insertAction = (field) {
          if (_element != null) _insert(_element!, field.key.toJS);
        };
      },
    ),
  );
}

class RichBodyPreview extends StatefulWidget {
  const RichBodyPreview({super.key, required this.html});
  final String html;
  @override
  State<RichBodyPreview> createState() => _RichBodyPreviewState();
}

class _RichBodyPreviewState extends State<RichBodyPreview> {
  web.HTMLElement? _element;
  @override
  void dispose() {
    if (_element != null) _disposePreview(_element!);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant RichBodyPreview old) {
    super.didUpdateWidget(old);
    if (_element != null && widget.html != old.html) {
      _preview(_element!, widget.html.toJS);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 440,
    child: HtmlElementView.fromTagName(
      tagName: 'div',
      onElementCreated: (element) {
        _element = element as web.HTMLElement;
        _preview(_element!, widget.html.toJS);
      },
    ),
  );
}
