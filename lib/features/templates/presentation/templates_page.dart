import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_theme.dart';
import '../domain/email_template.dart';
import '../domain/template_repository.dart';
import 'rich_body.dart';

const _categories = ['Marketing', 'Follow-up', 'Events'];

class TemplatesPage extends StatefulWidget {
  const TemplatesPage({super.key, required this.repository});
  final TemplateRepository repository;
  @override
  State<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends State<TemplatesPage> {
  late Future<List<EmailTemplate>> _future;
  String _filter = 'All templates';
  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() => _future = widget.repository.loadTemplates());
  }

  Future<void> _edit([EmailTemplate? template]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TemplateEditorPage(
          repository: widget.repository,
          template: template,
        ),
      ),
    );
    if (changed == true && mounted) _reload();
  }

  Future<void> _delete(EmailTemplate template) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete template?'),
        content: Text('Delete "${template.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.deleteTemplate(template.id);
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete template. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FutureBuilder<List<EmailTemplate>>(
      future: _future,
      builder: (context, snapshot) {
        final templates = snapshot.data ?? [];
        final visible = templates
            .where((t) => _filter == 'All templates' || t.category == _filter)
            .toList();
        return SingleChildScrollView(
          padding: MediaQuery.sizeOf(context).width < 800
              ? const EdgeInsets.fromLTRB(16, 18, 16, 12)
              : const EdgeInsets.fromLTRB(40, 34, 40, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final heading = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Email templates',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Create and manage your email templates',
                        style: TextStyle(color: mutedInk),
                      ),
                    ],
                  );
                  final button = ElevatedButton.icon(
                    onPressed: () => _edit(),
                    icon: const Icon(Icons.add),
                    label: const Text('New template'),
                  );
                  if (constraints.maxWidth < 480) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        heading,
                        const SizedBox(height: 12),
                        Align(alignment: Alignment.centerRight, child: button),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: heading),
                      const SizedBox(width: 20),
                      button,
                    ],
                  );
                },
              ),
              const SizedBox(height: 26),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ['All templates', ..._categories]
                    .map(
                      (c) => ChoiceChip(
                        label: Text(c),
                        selected: _filter == c,
                        onSelected: (_) => setState(() => _filter = c),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 22),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xfffff8e6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Personalize your emails with contact fields. Add them directly in the editor.',
                ),
              ),
              const SizedBox(height: 24),
              if (snapshot.connectionState != ConnectionState.done)
                const Center(child: CircularProgressIndicator())
              else if (snapshot.hasError)
                Center(
                  child: Column(
                    children: [
                      const Text('Could not load templates.'),
                      TextButton(
                        onPressed: _reload,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                )
              else if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: Text('No templates yet.')),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final count = constraints.maxWidth >= 1000
                        ? 3
                        : constraints.maxWidth >= 620
                        ? 2
                        : 1;
                    final width =
                        (constraints.maxWidth - (count - 1) * 16) / count;
                    return Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: visible
                          .map((t) => SizedBox(width: width, child: _card(t)))
                          .toList(),
                    );
                  },
                ),
            ],
          ),
        );
      },
    ),
  );
  Widget _card(EmailTemplate t) => InkWell(
    onTap: () => _edit(t),
    child: Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xffebe8f1)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 130,
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: Color(0xfff1ecfa),
              borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: Container(
              padding: const EdgeInsets.all(12),
              color: Colors.white,
              child: Text(
                _preview(t.body),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: mutedInk),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        t.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'edit') {
                          _edit(t);
                        } else {
                          _delete(t);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ],
                ),
                Text(
                  t.subject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: mutedInk),
                ),
                const SizedBox(height: 12),
                Chip(
                  label: Text(t.category),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

String _preview(List<TemplatePart> parts) =>
    parts.map((p) => p.field?.example ?? p.value).join();

class TemplateEditorPage extends StatefulWidget {
  const TemplateEditorPage({
    super.key,
    required this.repository,
    this.template,
  });
  final TemplateRepository repository;
  final EmailTemplate? template;
  @override
  State<TemplateEditorPage> createState() => _TemplateEditorPageState();
}

class _TemplateEditorPageState extends State<TemplateEditorPage> {
  late final TextEditingController _name, _subject;
  late final RichBodyController _body;
  late String _category;
  bool _saving = false, _dirty = false, _mobilePreview = false;
  @override
  void initState() {
    super.initState();
    final t = widget.template;
    _name = TextEditingController(text: t?.name ?? '');
    _subject = TextEditingController(text: t?.subject ?? '');
    _body = RichBodyController(t?.body ?? [], t?.bodyHtml);
    _category = t?.category ?? 'Marketing';
    _name.addListener(_changed);
    _subject.addListener(_changed);
    _body.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() => _dirty = true);
  }

  @override
  void dispose() {
    _name.dispose();
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<bool> _canLeave() async {
    if (!_dirty) return true;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Discard changes?'),
            content: const Text('Your unsaved changes will be lost.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep editing'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Discard'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _save() async {
    if (!richBodySupported && _body.hasRichContent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Open the web app to save email templates.'),
        ),
      );
      return;
    }
    final contentBytes =
        utf8.encode(_body.html).length +
        _body.parts.fold<int>(
          0,
          (total, part) => total + utf8.encode(part.value).length + 100,
        );
    if (contentBytes > 800000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Template is too large. Use smaller images or image links.',
          ),
        ),
      );
      return;
    }
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Enter a template name.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.repository.saveTemplate(
        EmailTemplate(
          id: widget.template?.id ?? '',
          name: _name.text,
          subject: _subject.text,
          category: _category,
          body: _body.parts,
          bodyHtml: richBodySupported ? _body.html : null,
        ),
      );
      if (mounted) {
        setState(() {
          _dirty = false;
          _saving = false;
        });
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save template. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty && !_saving,
    onPopInvokedWithResult: (didPop, result) async {
      if (!didPop && !_saving && await _canLeave() && context.mounted) {
        setState(() => _dirty = false);
        await WidgetsBinding.instance.endOfFrame;
        if (context.mounted) Navigator.of(context).pop();
      }
    },
    child: Scaffold(
      backgroundColor: const Color(0xfffaf9fd),
      appBar: AppBar(
        title: Text(widget.template == null ? 'New template' : 'Edit template'),
        actions: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving...' : 'Save template'),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final editor = _editor();
          final preview = _previewPanel();
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: constraints.maxWidth >= 850
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: editor),
                      const SizedBox(width: 24),
                      Expanded(flex: 2, child: preview),
                    ],
                  )
                : Column(
                    children: [editor, const SizedBox(height: 24), preview],
                  ),
          );
        },
      ),
    ),
  );
  Widget _editor() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Template details',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _name,
        decoration: const InputDecoration(
          labelText: 'Template name',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        initialValue: _categories.contains(_category)
            ? _category
            : _categories.first,
        decoration: const InputDecoration(
          labelText: 'Category',
          border: OutlineInputBorder(),
        ),
        items: _categories
            .map((c) => DropdownMenuItem(value: c, child: Text(c)))
            .toList(),
        onChanged: (v) {
          if (v != null) {
            setState(() {
              _category = v;
              _dirty = true;
            });
          }
        },
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _subject,
        decoration: const InputDecoration(
          labelText: 'Subject',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 22),
      const Text(
        'Email body',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      const Text(
        'Insert a contact field at the cursor:',
        style: TextStyle(color: mutedInk),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: TemplateField.values
            .map(
              (field) => ActionChip(
                avatar: const Icon(Icons.add, size: 15),
                label: Text(field.label),
                onPressed: !richBodySupported && _body.hasRichContent
                    ? null
                    : () => _body.insertField(field),
              ),
            )
            .toList(),
      ),
      const SizedBox(height: 12),
      RichBodyEditor(controller: _body),
    ],
  );
  Widget _previewPanel() => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xffe9e6ef)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Preview',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Desktop preview',
              onPressed: () => setState(() => _mobilePreview = false),
              icon: Icon(
                Icons.desktop_windows,
                color: _mobilePreview ? mutedInk : brandPurple,
              ),
            ),
            IconButton(
              tooltip: 'Mobile preview',
              onPressed: () => setState(() => _mobilePreview = true),
              icon: Icon(
                Icons.phone_android,
                color: _mobilePreview ? brandPurple : mutedInk,
              ),
            ),
          ],
        ),
        const Text(
          'Example contact data',
          style: TextStyle(color: mutedInk, fontSize: 12),
        ),
        const Divider(height: 28),
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: _mobilePreview ? 280 : 700),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _subject.text.isEmpty ? 'Subject' : _subject.text,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const Divider(height: 28),
                if (richBodySupported || _body.hasRichContent)
                  RichBodyPreview(html: _body.html)
                else
                  SelectableText(_preview(_body.parts)),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
