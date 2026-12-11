import 'package:material_ui/material_ui.dart';

import 'rich_body_common.dart';
import 'template_body_controller.dart';
export 'rich_body_common.dart';

const richBodySupported = false;

class RichBodyEditor extends StatefulWidget {
  const RichBodyEditor({super.key, required this.controller});
  final RichBodyController controller;
  @override
  State<RichBodyEditor> createState() => _RichBodyEditorState();
}

class _RichBodyEditorState extends State<RichBodyEditor> {
  late final TemplateBodyController _text;
  @override
  void initState() {
    super.initState();
    _text = TemplateBodyController(widget.controller.parts);
    _text.addListener(_changed);
    widget.controller.insertAction = _text.insertField;
  }

  void _changed() => widget.controller.updatePlain(_text.parts);
  @override
  void dispose() {
    widget.controller.insertAction = null;
    _text.removeListener(_changed);
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.controller.hasRichContent
      ? const Padding(
          padding: EdgeInsets.all(20),
          child: Text('Open the web app to edit this formatted template.'),
        )
      : TextField(
          controller: _text,
          minLines: 14,
          maxLines: 30,
          decoration: const InputDecoration(
            hintText: 'Write your email here...',
            border: OutlineInputBorder(),
          ),
        );
}

class RichBodyPreview extends StatelessWidget {
  const RichBodyPreview({super.key, required this.html});
  final String html;
  @override
  Widget build(BuildContext context) =>
      const Text('Open the web app to preview this formatted template.');
}
