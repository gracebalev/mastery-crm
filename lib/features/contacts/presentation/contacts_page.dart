import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/utils/csv_file_io.dart';
import '../../../core/utils/external_link.dart';
import '../domain/contact_repository.dart';
import '../domain/business_card_draft.dart';
import '../domain/entities.dart';
import '../../events/domain/event_repository.dart';
import 'contact_controller.dart';
import 'contact_dialog.dart';

enum _ContactLayout { table, grouped }

typedef _ConnectedChanged = void Function(Contact contact, bool value);
typedef _SelectionChanged = void Function(Contact contact, bool selected);

class ContactsPage extends StatefulWidget {
  const ContactsPage({
    super.key,
    required this.repository,
    required this.eventRepository,
  });
  final ContactRepository repository;
  final EventRepository eventRepository;

  @override
  State<ContactsPage> createState() => ContactsPageState();
}

class ContactsPageState extends State<ContactsPage> {
  static const _layoutPreferenceKey = 'contacts_layout';
  late final ContactController _controller;
  final Set<String> _expandedCompanyIds = {};
  final Set<String> _selectedContactIds = {};
  bool _isImporting = false;
  _ContactLayout _layout = _ContactLayout.table;

  @override
  void initState() {
    super.initState();
    _controller = ContactController(
      widget.repository,
      eventRepository: widget.eventRepository,
    );
    _restoreLayout();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<bool> openScannedContact(BusinessCardDraft draft) => showContactDialog(
    context: context,
    controller: _controller,
    initialDraft: draft,
  );

  Future<void> _restoreLayout() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_layoutPreferenceKey);
    if (!mounted || saved == null) return;
    setState(() {
      _layout = saved == _ContactLayout.grouped.name
          ? _ContactLayout.grouped
          : _ContactLayout.table;
    });
  }

  Future<void> _setLayout(_ContactLayout value) async {
    if (_layout == value) return;
    setState(() {
      _layout = value;
      if (value == _ContactLayout.grouped) _expandedCompanyIds.clear();
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_layoutPreferenceKey, value.name);
  }

  List<({Company company, Contact contact})> get _visibleContactRows {
    final rows = <({Company company, Contact contact})>[
      for (final group in _controller.visibleGroups)
        for (final contact in group.contacts)
          (company: group.company, contact: contact),
    ];
    rows.sort(
      (left, right) => left.contact.fullName.toLowerCase().compareTo(
        right.contact.fullName.toLowerCase(),
      ),
    );
    return rows;
  }

  Set<String> get _visibleContactIds =>
      _visibleContactRows.map((row) => row.contact.id).toSet();

  void _setContactSelected(Contact contact, bool selected) => setState(() {
    if (selected) {
      _selectedContactIds.add(contact.id);
    } else {
      _selectedContactIds.remove(contact.id);
    }
  });

  void _toggleVisibleSelection() => setState(() {
    final visibleIds = _visibleContactIds;
    if (visibleIds.isNotEmpty &&
        visibleIds.every(_selectedContactIds.contains)) {
      _selectedContactIds.removeAll(visibleIds);
    } else {
      _selectedContactIds.addAll(visibleIds);
    }
  });

  Widget _mobileFlatContacts() {
    final rows = _visibleContactRows;
    return ListView.separated(
      itemCount: rows.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final row = rows[index];
        final eventName = _controller.eventName(row.contact.sourceEventId);
        return _MobileContactTile(
          company: row.company,
          contact: row.contact,
          eventSource: eventName.isNotEmpty
              ? eventName
              : row.contact.sourceNote,
          onEdit: (contact) => showContactDialog(
            context: context,
            controller: _controller,
            contact: contact,
          ),
          onDelete: _confirmDelete,
          onConnectedChanged: _setConnected,
          selected: _selectedContactIds.contains(row.contact.id),
          onSelectionChanged: _setContactSelected,
          connectedUpdating: _controller.updatingConnectedIds.contains(
            row.contact.id,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 700) return _mobileContent();
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: constraints.maxWidth < 1280
                    ? 1280
                    : constraints.maxWidth,
                height: constraints.maxHeight,
                child: _content(),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _mobileContent() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Contacts',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            ElevatedButton.icon(
              onPressed: () =>
                  showContactDialog(context: context, controller: _controller),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _priorityFilterButton(),
              ),
            ),
            _mobileOptionsMenu(),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          onChanged: _controller.setGlobalSearch,
          decoration: const InputDecoration(
            hintText: 'Search contacts or companies',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: PopupMenuButton<EmailFilter>(
                initialValue: _controller.emailFilter,
                onSelected: _controller.setEmailFilter,
                itemBuilder: (context) => EmailFilter.values
                    .map(
                      (filter) => CheckedPopupMenuItem<EmailFilter>(
                        value: filter,
                        checked: filter == _controller.emailFilter,
                        child: Text(_emailFilterLabel(filter)),
                      ),
                    )
                    .toList(),
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    border: Border.all(color: borderColor),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.alternate_email, size: 18),
                      const SizedBox(width: 7),
                      Text(_emailFilterLabel(_controller.emailFilter)),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PopupMenuButton<ConnectedFilter>(
                initialValue: _controller.connectedFilter,
                onSelected: _controller.setConnectedFilter,
                itemBuilder: (context) => ConnectedFilter.values
                    .map(
                      (filter) => CheckedPopupMenuItem<ConnectedFilter>(
                        value: filter,
                        checked: filter == _controller.connectedFilter,
                        child: Text(_connectedFilterLabel(filter)),
                      ),
                    )
                    .toList(),
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    border: Border.all(color: borderColor),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.handshake_outlined, size: 17),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _connectedFilterLabel(_controller.connectedFilter),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'Column filters',
              onPressed: _controller.toggleFilters,
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        if (_controller.filtersVisible) ...[
          const SizedBox(height: 10),
          _mobileFilters(),
        ],
        const SizedBox(height: 12),
        Text(
          '${_controller.companies.length} companies · ${_controller.contacts.length} contacts',
          style: const TextStyle(color: mutedInk, fontSize: 12),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: _bulkPriorityControls(compact: true),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _controller.isLoading
              ? const Center(child: CircularProgressIndicator())
              : _controller.loadError != null
              ? _loadError()
              : _controller.visibleGroups.isEmpty
              ? _emptyState()
              : _layout == _ContactLayout.table
              ? _mobileFlatContacts()
              : ListView.separated(
                  itemCount: _controller.visibleGroups.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final group = _controller.visibleGroups[index];
                    final companyId = group.company.id;
                    return _CompanyCard(
                      key: ValueKey(companyId),
                      compact: true,
                      group: group,
                      eventNames: {
                        for (final event in _controller.events)
                          event.id: event.name,
                      },
                      expanded: _expandedCompanyIds.contains(companyId),
                      onToggle: () => setState(() {
                        if (!_expandedCompanyIds.add(companyId)) {
                          _expandedCompanyIds.remove(companyId);
                        }
                      }),
                      onAdd: (company) => showContactDialog(
                        context: context,
                        controller: _controller,
                        initialCompany: company,
                      ),
                      onEdit: (contact) => showContactDialog(
                        context: context,
                        controller: _controller,
                        contact: contact,
                      ),
                      onDelete: _confirmDelete,
                      onConnectedChanged: _setConnected,
                      selectedContactIds: _selectedContactIds,
                      onSelectionChanged: _setContactSelected,
                      updatingConnectedIds: _controller.updatingConnectedIds,
                    );
                  },
                ),
        ),
      ],
    ),
  );

  Widget _mobileFilters() {
    const labels = [
      'Company',
      'Contact',
      'Role',
      'Event',
      'LinkedIn',
      'Priority',
      'Segment',
    ];
    return Container(
      constraints: const BoxConstraints(maxHeight: 210),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListView.separated(
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) => TextField(
          onChanged: (value) =>
              _controller.setColumnFilter(labels[index], value),
          decoration: InputDecoration(
            labelText: labels[index],
            hintText: '3+ characters',
            isDense: true,
          ),
        ),
      ),
    );
  }

  Widget _content() => Padding(
    padding: const EdgeInsets.fromLTRB(40, 34, 40, 30),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Contacts',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Manage the people who receive your Mastery campaigns',
                    style: TextStyle(color: mutedInk),
                  ),
                ],
              ),
            ),
            ElevatedButton(
              onPressed: () =>
                  showContactDialog(context: context, controller: _controller),
              child: const Text('Add contact'),
            ),
          ],
        ),
        const SizedBox(height: 26),
        _toolbar(),
        if (_controller.filtersVisible) ...[
          const SizedBox(height: 10),
          _filters(),
        ],
        const SizedBox(height: 28),
        Row(
          children: [
            Text(
              '${_controller.companies.length} companies · ${_controller.contacts.length} contacts',
              style: const TextStyle(color: mutedInk),
            ),
            const SizedBox(width: 18),
            _bulkPriorityControls(compact: true),
            const Spacer(),
            _LayoutToggle(value: _layout, onChanged: _setLayout),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: _controller.isLoading
              ? const Center(child: CircularProgressIndicator())
              : _controller.loadError != null
              ? _loadError()
              : _controller.visibleGroups.isEmpty
              ? _emptyState()
              : _layout == _ContactLayout.table
              ? _FlatContactTable(
                  rows: _visibleContactRows,
                  eventNames: {
                    for (final event in _controller.events)
                      event.id: event.name,
                  },
                  onEdit: (contact) => showContactDialog(
                    context: context,
                    controller: _controller,
                    contact: contact,
                  ),
                  onDelete: _confirmDelete,
                  onConnectedChanged: _setConnected,
                  selectedContactIds: _selectedContactIds,
                  onSelectionChanged: _setContactSelected,
                  updatingConnectedIds: _controller.updatingConnectedIds,
                )
              : _GroupedContactTable(
                  groups: _controller.visibleGroups,
                  expandedCompanyIds: _expandedCompanyIds,
                  eventNames: {
                    for (final event in _controller.events)
                      event.id: event.name,
                  },
                  onToggle: (companyId) => setState(() {
                    if (!_expandedCompanyIds.add(companyId)) {
                      _expandedCompanyIds.remove(companyId);
                    }
                  }),
                  onAdd: (company) => showContactDialog(
                    context: context,
                    controller: _controller,
                    initialCompany: company,
                  ),
                  onEdit: (contact) => showContactDialog(
                    context: context,
                    controller: _controller,
                    contact: contact,
                  ),
                  onDelete: _confirmDelete,
                  onConnectedChanged: _setConnected,
                  selectedContactIds: _selectedContactIds,
                  onSelectionChanged: _setContactSelected,
                  updatingConnectedIds: _controller.updatingConnectedIds,
                ),
        ),
      ],
    ),
  );

  Widget _toolbar() => Container(
    height: 68,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: borderColor),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 250,
          child: TextField(
            onChanged: _controller.setGlobalSearch,
            decoration: const InputDecoration(
              hintText: 'Search companies or contacts',
              prefixIcon: Icon(Icons.search, size: 19),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              fillColor: Color(0xFFF7F6F9),
            ),
          ),
        ),
        const SizedBox(width: 10),
        OutlinedButton.icon(
          onPressed: _controller.toggleFilters,
          icon: const Icon(Icons.tune, size: 17),
          label: const Text('Filters'),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<EmailFilter>(
          initialValue: _controller.emailFilter,
          tooltip: 'Filter by email status',
          onSelected: _controller.setEmailFilter,
          itemBuilder: (context) => EmailFilter.values
              .map(
                (filter) => CheckedPopupMenuItem<EmailFilter>(
                  value: filter,
                  checked: filter == _controller.emailFilter,
                  child: Text(_emailFilterLabel(filter)),
                ),
              )
              .toList(),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.alternate_email, size: 17),
                const SizedBox(width: 7),
                Text(_emailFilterLabel(_controller.emailFilter)),
                const SizedBox(width: 5),
                const Icon(Icons.arrow_drop_down, size: 18),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<ConnectedFilter>(
          initialValue: _controller.connectedFilter,
          tooltip: 'Filter by LinkedIn connection status',
          onSelected: _controller.setConnectedFilter,
          itemBuilder: (context) => ConnectedFilter.values
              .map(
                (filter) => CheckedPopupMenuItem<ConnectedFilter>(
                  value: filter,
                  checked: filter == _controller.connectedFilter,
                  child: Text(_connectedFilterLabel(filter)),
                ),
              )
              .toList(),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.handshake_outlined, size: 17),
                const SizedBox(width: 7),
                Text(_connectedFilterLabel(_controller.connectedFilter)),
                const SizedBox(width: 5),
                const Icon(Icons.arrow_drop_down, size: 18),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        _priorityFilterButton(),
        const Spacer(),
        TextButton.icon(
          onPressed: _isImporting ? null : _importCsv,
          icon: const Icon(Icons.upload_file, size: 18),
          label: Text(_isImporting ? 'Importing...' : 'Import CSV'),
        ),
        const SizedBox(width: 4),
        TextButton.icon(
          onPressed: _exportCsv,
          icon: const Icon(Icons.download, size: 18),
          label: const Text('Export CSV'),
        ),
        const SizedBox(width: 12),
        Text(
          '${_controller.contacts.length} contacts',
          style: const TextStyle(color: mutedInk, fontSize: 12),
        ),
      ],
    ),
  );

  Widget _filters() {
    const labels = [
      'Company',
      'Contact',
      'Role',
      'Event',
      'LinkedIn',
      'Priority',
      'Segment',
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: labels
            .map(
              (label) => Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TextField(
                    onChanged: (value) =>
                        _controller.setColumnFilter(label, value),
                    decoration: InputDecoration(
                      labelText: label,
                      hintText: '3+ characters',
                      isDense: true,
                    ),
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  String _emailFilterLabel(EmailFilter filter) => switch (filter) {
    EmailFilter.all => 'All emails',
    EmailFilter.missing => 'Missing email',
    EmailFilter.hasEmail => 'Has email',
  };

  String _connectedFilterLabel(ConnectedFilter filter) => switch (filter) {
    ConnectedFilter.all => 'All connections',
    ConnectedFilter.connected => 'Connected',
    ConnectedFilter.notConnected => 'Not connected',
  };

  Widget _priorityFilterButton() => PopupMenuButton<PriorityFilter>(
    initialValue: _controller.priorityFilter,
    tooltip: 'Filter by priority',
    onSelected: _controller.setPriorityFilter,
    itemBuilder: (context) => PriorityFilter.values
        .map(
          (filter) => CheckedPopupMenuItem<PriorityFilter>(
            value: filter,
            checked: filter == _controller.priorityFilter,
            child: Text(filter.label),
          ),
        )
        .toList(),
    child: Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.flag_outlined, size: 17),
          const SizedBox(width: 7),
          Text(_controller.priorityFilter.label),
          const SizedBox(width: 5),
          const Icon(Icons.arrow_drop_down, size: 18),
        ],
      ),
    ),
  );

  Widget _mobileOptionsMenu() => PopupMenuButton<String>(
    tooltip: 'View and CSV options',
    onSelected: (value) {
      if (value == 'import') {
        _importCsv();
      } else if (value == 'export') {
        _exportCsv();
      } else if (value == 'table') {
        _setLayout(_ContactLayout.table);
      } else if (value == 'grouped') {
        _setLayout(_ContactLayout.grouped);
      }
    },
    itemBuilder: (_) => [
      CheckedPopupMenuItem(
        value: 'table',
        checked: _layout == _ContactLayout.table,
        child: const Text('Table view'),
      ),
      CheckedPopupMenuItem(
        value: 'grouped',
        checked: _layout == _ContactLayout.grouped,
        child: const Text('Group by company'),
      ),
      const PopupMenuDivider(),
      const PopupMenuItem(value: 'import', child: Text('Import CSV')),
      const PopupMenuItem(value: 'export', child: Text('Export CSV')),
    ],
  );

  Widget _bulkPriorityControls({bool compact = false}) {
    final visibleIds = _visibleContactIds;
    final visibleSelected = visibleIds
        .where(_selectedContactIds.contains)
        .length;
    final allVisibleSelected =
        visibleIds.isNotEmpty && visibleSelected == visibleIds.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Checkbox(
          value: allVisibleSelected
              ? true
              : visibleSelected == 0
              ? false
              : null,
          tristate: true,
          onChanged: visibleIds.isEmpty
              ? null
              : (_) => _toggleVisibleSelection(),
        ),
        TextButton(
          onPressed: visibleIds.isEmpty ? null : _toggleVisibleSelection,
          child: Text(
            compact
                ? 'Select filtered'
                : 'Select filtered (${visibleIds.length})',
          ),
        ),
        if (_selectedContactIds.isNotEmpty) ...[
          const SizedBox(width: 6),
          PopupMenuButton<ContactPriority>(
            enabled: !_controller.isUpdatingPriorities,
            tooltip: 'Set priority for selected contacts',
            onSelected: _applyPriority,
            itemBuilder: (_) => ContactPriority.values
                .map(
                  (priority) => PopupMenuItem(
                    value: priority,
                    child: Text(priority.label),
                  ),
                )
                .toList(),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border.all(color: borderColor),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_controller.isUpdatingPriorities)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(Icons.flag_outlined, size: 17),
                  const SizedBox(width: 7),
                  Text(
                    _controller.isUpdatingPriorities
                        ? 'Applying...'
                        : 'Set priority (${_selectedContactIds.length})',
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_drop_down, size: 18),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _applyPriority(ContactPriority priority) async {
    try {
      await _controller.setPriorityForContacts(_selectedContactIds, priority);
      if (!mounted) return;
      setState(_selectedContactIds.clear);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Priority set to ${priority.label}.')),
      );
    } on StateError catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update priority: ${error.message}')),
      );
    }
  }

  Widget _emptyState() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.people_outline, size: 52, color: mutedInk),
        const SizedBox(height: 14),
        Text(
          _controller.contacts.isEmpty
              ? 'Your contact list is empty'
              : 'No contacts match these filters',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 7),
        Text(
          _controller.contacts.isEmpty
              ? 'Import a CSV file or add the first contact.'
              : 'Try changing the search or column filters.',
          style: const TextStyle(color: mutedInk),
        ),
        if (_controller.contacts.isEmpty) ...[
          const SizedBox(height: 18),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: _isImporting ? null : _importCsv,
                icon: const Icon(Icons.upload_file),
                label: Text(_isImporting ? 'Importing...' : 'Import CSV'),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: () => showContactDialog(
                  context: context,
                  controller: _controller,
                ),
                child: const Text('Add contact'),
              ),
            ],
          ),
        ],
      ],
    ),
  );

  Widget _loadError() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cloud_off_outlined, size: 48, color: mutedInk),
        const SizedBox(height: 12),
        Text(
          'Could not load contacts',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        Text(
          _controller.loadError ?? '',
          style: const TextStyle(color: mutedInk),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: _controller.reload,
          child: const Text('Try again'),
        ),
      ],
    ),
  );

  Future<void> _importCsv() async {
    if (_isImporting) return;
    final source = await pickCsvFile();
    if (!mounted || source == null) return;

    setState(() => _isImporting = true);
    final progressDialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: Row(
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            SizedBox(width: 18),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Importing contacts',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Please keep this page open while the CSV is processed.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    ImportResult result;
    try {
      result = await _controller.importCsv(source);
      if (result.imported > 0) await _controller.reload();
    } on StateError catch (error) {
      result = ImportResult(imported: 0, skipped: 0, errors: [error.message]);
    } finally {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        await progressDialog;
        setState(() => _isImporting = false);
      }
    }
    if (!mounted) return;

    final isFailure = result.imported == 0;
    final hasSkippedRows = result.skipped > 0 || result.errors.isNotEmpty;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          isFailure
              ? Icons.error_outline
              : hasSkippedRows
              ? Icons.warning_amber_rounded
              : Icons.check_circle_outline,
          color: isFailure
              ? Theme.of(context).colorScheme.error
              : hasSkippedRows
              ? Colors.orange.shade700
              : Colors.green.shade700,
          size: 40,
        ),
        title: Text(
          isFailure
              ? 'Import failed'
              : hasSkippedRows
              ? 'Import completed with skipped rows'
              : 'Import successful',
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isFailure
                    ? 'No contacts were imported.'
                    : '${result.imported} contacts imported. The list has been refreshed.',
              ),
              if (result.skipped > 0) ...[
                const SizedBox(height: 6),
                Text('${result.skipped} rows skipped.'),
              ],
              if (result.errors.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  isFailure ? 'What went wrong' : 'Skipped rows',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: SingleChildScrollView(
                    child: Text(result.errors.join('\n')),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportCsv() async {
    final saved = await downloadCsvFile(
      'mastery-contacts.csv',
      _controller.exportCsv(),
    );
    if (!saved) return;
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('CSV export saved.')));
  }

  Future<void> _confirmDelete(Contact contact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete contact?'),
        content: Text(
          '${contact.fullName} will be removed. The company will remain in the directory.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _controller.deleteContact(contact);
    } on StateError catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _setConnected(Contact contact, bool value) async {
    try {
      await _controller.setConnected(contact, value);
    } on StateError catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update Connected: ${error.message}')),
      );
    }
  }
}

class _LayoutToggle extends StatelessWidget {
  const _LayoutToggle({required this.value, required this.onChanged});

  final _ContactLayout value;
  final ValueChanged<_ContactLayout> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: const Color(0xFFF3F1F6),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: borderColor),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _item(
          context,
          layout: _ContactLayout.table,
          icon: Icons.table_rows_outlined,
          label: 'Table',
        ),
        _item(
          context,
          layout: _ContactLayout.grouped,
          icon: Icons.view_agenda_outlined,
          label: 'Grouped',
        ),
      ],
    ),
  );

  Widget _item(
    BuildContext context, {
    required _ContactLayout layout,
    required IconData icon,
    required String label,
  }) {
    final selected = value == layout;
    return Tooltip(
      message: layout == _ContactLayout.table
          ? 'Show a flat contact table'
          : 'Group contacts by company',
      child: InkWell(
        onTap: () => onChanged(layout),
        borderRadius: BorderRadius.circular(7),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? brandPurple : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: selected ? Colors.white : mutedInk),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlatContactTable extends StatelessWidget {
  const _FlatContactTable({
    required this.rows,
    required this.eventNames,
    required this.onEdit,
    required this.onDelete,
    required this.onConnectedChanged,
    required this.updatingConnectedIds,
    required this.selectedContactIds,
    required this.onSelectionChanged,
  });

  final List<({Company company, Contact contact})> rows;
  final Map<String, String> eventNames;
  final ValueChanged<Contact> onEdit;
  final ValueChanged<Contact> onDelete;
  final _ConnectedChanged onConnectedChanged;
  final Set<String> updatingConnectedIds;
  final Set<String> selectedContactIds;
  final _SelectionChanged onSelectionChanged;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: borderColor),
      borderRadius: BorderRadius.circular(12),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        const _ContactHeader(showCompany: true),
        Expanded(
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              return _ContactRow(
                contact: row.contact,
                company: row.company,
                showCompany: true,
                eventSource:
                    eventNames[row.contact.sourceEventId] ??
                    row.contact.sourceNote,
                onEdit: onEdit,
                onDelete: onDelete,
                onConnectedChanged: onConnectedChanged,
                connectedUpdating: updatingConnectedIds.contains(
                  row.contact.id,
                ),
                selected: selectedContactIds.contains(row.contact.id),
                onSelectionChanged: onSelectionChanged,
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _GroupedContactTable extends StatelessWidget {
  const _GroupedContactTable({
    required this.groups,
    required this.expandedCompanyIds,
    required this.eventNames,
    required this.onToggle,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onConnectedChanged,
    required this.updatingConnectedIds,
    required this.selectedContactIds,
    required this.onSelectionChanged,
  });

  final List<CompanyContactGroup> groups;
  final Set<String> expandedCompanyIds;
  final Map<String, String> eventNames;
  final ValueChanged<String> onToggle;
  final ValueChanged<Company> onAdd;
  final ValueChanged<Contact> onEdit;
  final ValueChanged<Contact> onDelete;
  final _ConnectedChanged onConnectedChanged;
  final Set<String> updatingConnectedIds;
  final Set<String> selectedContactIds;
  final _SelectionChanged onSelectionChanged;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: borderColor),
      borderRadius: BorderRadius.circular(12),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        const _ContactHeader(),
        Expanded(
          child: ListView.builder(
            itemCount: groups.length,
            itemBuilder: (context, index) {
              final group = groups[index];
              return _CompanyGroupSection(
                group: group,
                eventNames: eventNames,
                expanded: expandedCompanyIds.contains(group.company.id),
                onToggle: () => onToggle(group.company.id),
                onAdd: () => onAdd(group.company),
                onEdit: onEdit,
                onDelete: onDelete,
                onConnectedChanged: onConnectedChanged,
                updatingConnectedIds: updatingConnectedIds,
                selectedContactIds: selectedContactIds,
                onSelectionChanged: onSelectionChanged,
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _CompanyGroupSection extends StatelessWidget {
  const _CompanyGroupSection({
    required this.group,
    required this.eventNames,
    required this.expanded,
    required this.onToggle,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onConnectedChanged,
    required this.updatingConnectedIds,
    required this.selectedContactIds,
    required this.onSelectionChanged,
  });

  final CompanyContactGroup group;
  final Map<String, String> eventNames;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onAdd;
  final ValueChanged<Contact> onEdit;
  final ValueChanged<Contact> onDelete;
  final _ConnectedChanged onConnectedChanged;
  final Set<String> updatingConnectedIds;
  final Set<String> selectedContactIds;
  final _SelectionChanged onSelectionChanged;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Material(
        color: const Color(0xFFFAF9FC),
        child: InkWell(
          onTap: onToggle,
          child: SizedBox(
            height: 46,
            child: Padding(
              padding: const EdgeInsets.only(left: 12, right: 8),
              child: Row(
                children: [
                  Icon(
                    expanded ? Icons.expand_more : Icons.chevron_right,
                    size: 20,
                    color: mutedInk,
                  ),
                  const SizedBox(width: 7),
                  _CompanyAvatar(name: group.company.name, size: 28),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      group.company.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${group.contacts.length}',
                    style: const TextStyle(color: mutedInk, fontSize: 12),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Add contact to ${group.company.name}',
                    onPressed: onAdd,
                    icon: const Icon(Icons.add, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      if (expanded)
        for (final contact in group.contacts)
          _ContactRow(
            contact: contact,
            eventSource:
                eventNames[contact.sourceEventId] ?? contact.sourceNote,
            onEdit: onEdit,
            onDelete: onDelete,
            onConnectedChanged: onConnectedChanged,
            connectedUpdating: updatingConnectedIds.contains(contact.id),
            selected: selectedContactIds.contains(contact.id),
            onSelectionChanged: onSelectionChanged,
          ),
    ],
  );
}

class _MobileContactTile extends StatelessWidget {
  const _MobileContactTile({
    required this.company,
    required this.contact,
    this.eventSource,
    required this.onEdit,
    required this.onDelete,
    required this.onConnectedChanged,
    required this.connectedUpdating,
    required this.selected,
    required this.onSelectionChanged,
  });

  final Company company;
  final Contact contact;
  final String? eventSource;
  final ValueChanged<Contact> onEdit;
  final ValueChanged<Contact> onDelete;
  final _ConnectedChanged onConnectedChanged;
  final bool connectedUpdating;
  final bool selected;
  final _SelectionChanged onSelectionChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFF7F3FF) : Colors.white,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onLongPress: () => onSelectionChanged(contact, !selected),
        child: _MobileContactBody(
          contact: contact,
          companyName: company.name,
          eventSource: eventSource,
          selected: selected,
          connectedUpdating: connectedUpdating,
          onSelectionChanged: onSelectionChanged,
          onConnectedChanged: onConnectedChanged,
          onEdit: onEdit,
          onDelete: onDelete,
        ),
      ),
    );
  }
}

class _CompanyCard extends StatelessWidget {
  const _CompanyCard({
    super.key,
    this.compact = false,
    required this.group,
    required this.eventNames,
    required this.expanded,
    required this.onToggle,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onConnectedChanged,
    required this.updatingConnectedIds,
    required this.selectedContactIds,
    required this.onSelectionChanged,
  });
  final bool compact;
  final CompanyContactGroup group;
  final Map<String, String> eventNames;
  final bool expanded;
  final VoidCallback onToggle;
  final ValueChanged<Company> onAdd;
  final ValueChanged<Contact> onEdit;
  final ValueChanged<Contact> onDelete;
  final _ConnectedChanged onConnectedChanged;
  final Set<String> updatingConnectedIds;
  final Set<String> selectedContactIds;
  final _SelectionChanged onSelectionChanged;

  @override
  Widget build(BuildContext context) {
    if (compact) return _compactCard(context);
    final company = group.company;
    final contacts = group.contacts;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_right,
                    color: mutedInk,
                  ),
                  const SizedBox(width: 10),
                  _CompanyAvatar(name: company.name),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          company.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (company.domain != null)
                          Text(
                            company.domain!,
                            style: const TextStyle(
                              color: mutedInk,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    width: 110,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F3F8),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${contacts.length} ${contacts.length == 1 ? 'contact' : 'contacts'}',
                      style: const TextStyle(fontSize: 12, color: mutedInk),
                    ),
                  ),
                  const SizedBox(width: 14),
                  OutlinedButton.icon(
                    onPressed: () => onAdd(company),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add contact'),
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 1),
            const _ContactHeader(),
            if (contacts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No contacts in this company.',
                  style: TextStyle(color: mutedInk),
                ),
              )
            else
              ...contacts.map(
                (contact) => _ContactRow(
                  contact: contact,
                  eventSource:
                      eventNames[contact.sourceEventId] ?? contact.sourceNote,
                  onEdit: onEdit,
                  onDelete: onDelete,
                  onConnectedChanged: onConnectedChanged,
                  connectedUpdating: updatingConnectedIds.contains(contact.id),
                  selected: selectedContactIds.contains(contact.id),
                  onSelectionChanged: onSelectionChanged,
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _compactCard(BuildContext context) {
    final company = group.company;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
              child: Row(
                children: [
                  Icon(
                    expanded ? Icons.expand_more : Icons.chevron_right,
                    color: mutedInk,
                  ),
                  const SizedBox(width: 6),
                  _CompanyAvatar(name: company.name),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          company.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${group.contacts.length} ${group.contacts.length == 1 ? 'contact' : 'contacts'}',
                          style: const TextStyle(color: mutedInk, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Add contact',
                    onPressed: () => onAdd(company),
                    icon: const Icon(Icons.person_add_alt_1, size: 20),
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 1),
            if (group.contacts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'No contacts in this company.',
                  style: TextStyle(color: mutedInk),
                ),
              )
            else
              ...group.contacts.map((contact) {
                final source =
                    eventNames[contact.sourceEventId] ?? contact.sourceNote;
                final selected = selectedContactIds.contains(contact.id);
                return Container(
                  decoration: BoxDecoration(
                    color: selected ? const Color(0xFFF7F3FF) : Colors.white,
                    border: const Border(top: BorderSide(color: borderColor)),
                  ),
                  child: InkWell(
                    onLongPress: () => onSelectionChanged(contact, !selected),
                    child: _MobileContactBody(
                      contact: contact,
                      eventSource: source,
                      selected: selected,
                      connectedUpdating: updatingConnectedIds.contains(
                        contact.id,
                      ),
                      onSelectionChanged: onSelectionChanged,
                      onConnectedChanged: onConnectedChanged,
                      onEdit: onEdit,
                      onDelete: onDelete,
                    ),
                  ),
                );
              }),
          ],
        ],
      ),
    );
  }
}

class _MobileContactBody extends StatelessWidget {
  const _MobileContactBody({
    required this.contact,
    this.companyName,
    this.eventSource,
    required this.selected,
    required this.connectedUpdating,
    required this.onSelectionChanged,
    required this.onConnectedChanged,
    required this.onEdit,
    required this.onDelete,
  });

  final Contact contact;
  final String? companyName;
  final String? eventSource;
  final bool selected;
  final bool connectedUpdating;
  final _SelectionChanged onSelectionChanged;
  final _ConnectedChanged onConnectedChanged;
  final ValueChanged<Contact> onEdit;
  final ValueChanged<Contact> onDelete;

  @override
  Widget build(BuildContext context) {
    final primaryDetails = [
      if (companyName?.isNotEmpty == true) companyName!,
      if (contact.role?.isNotEmpty == true) contact.role!,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 11, 6, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: const Color(0xFFEFE8FF),
            child: Text(
              _initials(contact.fullName),
              style: const TextStyle(
                color: brandPurple,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        contact.fullName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    _MobileSelectionControl(
                      selected: selected,
                      onChanged: (value) => onSelectionChanged(contact, value),
                    ),
                    _MobileConnectedControl(
                      connected: contact.isConnected,
                      updating: connectedUpdating,
                      onPressed: () =>
                          onConnectedChanged(contact, !contact.isConnected),
                    ),
                    SizedBox(
                      width: 30,
                      height: 30,
                      child: PopupMenuButton<String>(
                        tooltip: 'Contact actions',
                        padding: EdgeInsets.zero,
                        iconSize: 19,
                        onSelected: (value) => value == 'edit'
                            ? onEdit(contact)
                            : onDelete(contact),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                _EmailStatusText(contact: contact),
                if (primaryDetails.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    primaryDetails.join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: ink,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                ],
                if (eventSource?.isNotEmpty == true) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Event: $eventSource',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: mutedInk,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                ],
                if (contact.priority != ContactPriority.unassigned ||
                    contact.segments.isNotEmpty ||
                    contact.linkedinUrl != null) ...[
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (contact.priority != ContactPriority.unassigned)
                        _PriorityBadge(priority: contact.priority),
                      ...contact.segments.map(
                        (segment) => _MobileSegmentChip(label: segment),
                      ),
                      if (contact.linkedinUrl != null)
                        InkWell(
                          onTap: () => openExternalLink(contact.linkedinUrl!),
                          borderRadius: BorderRadius.circular(8),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 3,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.open_in_new_rounded,
                                  size: 12,
                                  color: brandPurple,
                                ),
                                SizedBox(width: 3),
                                Text(
                                  'LinkedIn',
                                  style: TextStyle(
                                    color: brandPurple,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _initials(String name) => name
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();
}

class _MobileSelectionControl extends StatelessWidget {
  const _MobileSelectionControl({
    required this.selected,
    required this.onChanged,
  });

  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: selected ? 'Remove from selection' : 'Select contact',
    child: SizedBox(
      width: 30,
      height: 30,
      child: Transform.scale(
        scale: 0.78,
        child: Checkbox(
          value: selected,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onChanged: (value) => onChanged(value ?? false),
        ),
      ),
    ),
  );
}

class _MobileConnectedControl extends StatelessWidget {
  const _MobileConnectedControl({
    required this.connected,
    required this.updating,
    required this.onPressed,
  });

  final bool connected;
  final bool updating;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: connected ? 'Connected on LinkedIn' : 'Not connected on LinkedIn',
    child: SizedBox(
      width: 30,
      height: 30,
      child: IconButton(
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        onPressed: updating ? null : onPressed,
        icon: updating
            ? const SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                connected ? Icons.link_rounded : Icons.link_off_rounded,
                size: 18,
                color: connected ? brandPurple : mutedInk,
              ),
      ),
    ),
  );
}

class _MobileSegmentChip extends StatelessWidget {
  const _MobileSegmentChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 130),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: const Color(0xFFEFE8FF),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: brandPurple,
        fontSize: 10,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _ContactHeader extends StatelessWidget {
  const _ContactHeader({this.showCompany = false});
  final bool showCompany;
  @override
  Widget build(BuildContext context) => Container(
    color: const Color(0xFFF7F6F9),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    child: Row(
      children: [
        const SizedBox(width: 42),
        if (showCompany)
          const Expanded(flex: 2, child: Text('COMPANY', style: _headerStyle)),
        const Expanded(flex: 3, child: Text('CONTACT', style: _headerStyle)),
        const Expanded(flex: 2, child: Text('ROLE', style: _headerStyle)),
        const Expanded(flex: 3, child: Text('EVENT', style: _headerStyle)),
        const Expanded(flex: 3, child: Text('LINKEDIN', style: _headerStyle)),
        const Expanded(flex: 2, child: Text('CONNECTED', style: _headerStyle)),
        const Expanded(flex: 2, child: Text('PRIORITY', style: _headerStyle)),
        const Expanded(flex: 2, child: Text('SEGMENT', style: _headerStyle)),
        const SizedBox(width: 42),
      ],
    ),
  );
  static const _headerStyle = TextStyle(
    fontSize: 10,
    color: Color(0xFF948E9E),
    fontWeight: FontWeight.w600,
  );
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.contact,
    this.company,
    this.showCompany = false,
    this.eventSource,
    required this.onEdit,
    required this.onDelete,
    required this.onConnectedChanged,
    required this.connectedUpdating,
    required this.selected,
    required this.onSelectionChanged,
  });
  final Contact contact;
  final Company? company;
  final bool showCompany;
  final String? eventSource;
  final ValueChanged<Contact> onEdit;
  final ValueChanged<Contact> onDelete;
  final _ConnectedChanged onConnectedChanged;
  final bool connectedUpdating;
  final bool selected;
  final _SelectionChanged onSelectionChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    decoration: BoxDecoration(
      color: selected ? const Color(0xFFF7F3FF) : Colors.white,
      border: const Border(top: BorderSide(color: borderColor)),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 42,
          child: Checkbox(
            value: selected,
            onChanged: (value) => onSelectionChanged(contact, value ?? false),
          ),
        ),
        if (showCompany)
          Expanded(
            flex: 2,
            child: Row(
              children: [
                _CompanyAvatar(name: company?.name ?? '', size: 28),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    company?.name ?? '—',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
            ),
          ),
        Expanded(
          flex: 3,
          child: Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: const Color(0xFFEFE8FF),
                child: Text(
                  _initials(contact.fullName),
                  style: const TextStyle(
                    color: brandPurple,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.fullName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    _EmailStatusText(contact: contact),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 2,
          child: Text(contact.role ?? '—', overflow: TextOverflow.ellipsis),
        ),
        Expanded(
          flex: 3,
          child: Text(eventSource ?? '—', overflow: TextOverflow.ellipsis),
        ),
        Expanded(
          flex: 3,
          child: contact.linkedinUrl == null
              ? const Text('—', style: TextStyle(color: mutedInk))
              : Align(
                  alignment: Alignment.centerLeft,
                  child: Tooltip(
                    message: contact.linkedinUrl!,
                    child: TextButton.icon(
                      onPressed: () => openExternalLink(contact.linkedinUrl!),
                      icon: const Icon(Icons.open_in_new_rounded, size: 13),
                      label: const Text('LinkedIn'),
                      style: TextButton.styleFrom(
                        foregroundColor: brandPurple,
                        backgroundColor: const Color(0xFFF7F3FF),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: const BorderSide(color: Color(0xFFDDD0FA)),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        Expanded(
          flex: 2,
          child: Align(
            alignment: Alignment.centerLeft,
            child: _ConnectedToggle(
              connected: contact.isConnected,
              updating: connectedUpdating,
              onChanged: (value) => onConnectedChanged(contact, value),
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: Align(
            alignment: Alignment.centerLeft,
            child: _PriorityBadge(priority: contact.priority),
          ),
        ),
        Expanded(
          flex: 2,
          child: contact.segments.isEmpty
              ? const Text('—', style: TextStyle(color: mutedInk))
              : Align(
                  alignment: Alignment.centerLeft,
                  child: Tooltip(
                    message: contact.segments.join(', '),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 88),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFE8FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        contact.segments.join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: brandPurple,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        SizedBox(
          width: 42,
          child: PopupMenuButton<String>(
            tooltip: 'Contact actions',
            onSelected: (value) =>
                value == 'edit' ? onEdit(contact) : onDelete(contact),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ),
      ],
    ),
  );

  String _initials(String name) => name
      .trim()
      .split(RegExp(r'\s+'))
      .where((item) => item.isNotEmpty)
      .take(2)
      .map((item) => item[0].toUpperCase())
      .join();
}

class _ConnectedToggle extends StatelessWidget {
  const _ConnectedToggle({
    required this.connected,
    required this.updating,
    required this.onChanged,
  });

  final bool connected;
  final bool updating;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: connected ? 'Mark as not connected' : 'Mark as connected',
    child: SizedBox(
      width: 42,
      height: 30,
      child: FittedBox(
        fit: BoxFit.contain,
        child: Switch.adaptive(
          value: connected,
          onChanged: updating ? null : onChanged,
          activeTrackColor: const Color(0xFF7B4EC9),
        ),
      ),
    ),
  );
}

class _PriorityBadge extends StatelessWidget {
  const _PriorityBadge({required this.priority});

  final ContactPriority priority;

  @override
  Widget build(BuildContext context) {
    if (priority == ContactPriority.unassigned) {
      return const Text('—', style: TextStyle(color: mutedInk));
    }
    final (background, foreground) = switch (priority) {
      ContactPriority.actionFirst => (
        const Color(0xFFFFE7E7),
        const Color(0xFFA13A3A),
      ),
      ContactPriority.actionSecond => (
        const Color(0xFFFFF1D6),
        const Color(0xFF8A5A00),
      ),
      ContactPriority.actionThird => (
        const Color(0xFFE9F0FF),
        const Color(0xFF365A9E),
      ),
      ContactPriority.unassigned => (Colors.transparent, mutedInk),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        priority.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: foreground,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _CompanyAvatar extends StatelessWidget {
  const _CompanyAvatar({required this.name, this.size = 40});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xFF261950),
      borderRadius: BorderRadius.circular(size >= 36 ? 10 : 7),
    ),
    child: Text(
      name
          .trim()
          .split(RegExp(r'\s+'))
          .take(2)
          .map((word) => word.isEmpty ? '' : word[0].toUpperCase())
          .join(),
      style: TextStyle(
        color: Colors.white,
        fontSize: size >= 36 ? 14 : 10,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class LegacySidebar extends StatelessWidget {
  const LegacySidebar({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 232,
    color: Colors.white,
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: brandPurple,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'M',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'mastery',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                Text(
                  'EMAIL STUDIO',
                  style: TextStyle(
                    fontSize: 9,
                    color: brandPurple,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 34),
        const Text(
          'WORKSPACE',
          style: TextStyle(
            color: mutedInk,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        const _NavItem(icon: Icons.home_outlined, label: 'Overview'),
        const _NavItem(
          icon: Icons.radio_button_checked,
          label: 'Contacts',
          selected: true,
        ),
        const _NavItem(icon: Icons.calendar_today_outlined, label: 'Events'),
        const _NavItem(icon: Icons.diamond_outlined, label: 'Templates'),
        const _NavItem(icon: Icons.north_east, label: 'Campaigns'),
        const _NavItem(
          icon: Icons.auto_awesome_outlined,
          label: 'Brand settings',
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFEFE8FF),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Monthly sends',
                style: TextStyle(color: brandPurple, fontSize: 11),
              ),
              SizedBox(height: 8),
              Text('0 / 10,000', style: TextStyle(fontWeight: FontWeight.w600)),
              SizedBox(height: 8),
              LinearProgressIndicator(
                value: 0,
                minHeight: 5,
                borderRadius: BorderRadius.all(Radius.circular(5)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const CircleAvatar(
              radius: 18,
              backgroundColor: Color(0xFFFFF3D6),
              child: Text('AM', style: TextStyle(fontSize: 11, color: ink)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    FirebaseAuth.instance.currentUser?.displayName ??
                        'Mastery Admin',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    FirebaseAuth.instance.currentUser?.email ?? '',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: mutedInk),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Sign out',
              onPressed: FirebaseAuth.instance.signOut,
              icon: const Icon(Icons.logout, size: 18),
            ),
          ],
        ),
      ],
    ),
  );
}

class _EmailStatusText extends StatelessWidget {
  const _EmailStatusText({required this.contact});

  final Contact contact;

  @override
  Widget build(BuildContext context) => Text(
    contact.primaryEmail?.address ?? 'No email',
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: contact.hasPrimaryEmail ? positiveInk : negativeInk,
      fontSize: 12,
      fontWeight: FontWeight.w500,
    ),
  );
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    this.selected = false,
  });
  final IconData icon;
  final String label;
  final bool selected;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
    decoration: BoxDecoration(
      color: selected ? const Color(0xFFF4EFFF) : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Row(
      children: [
        Icon(icon, size: 17, color: selected ? brandPurple : mutedInk),
        const SizedBox(width: 11),
        Text(
          label,
          style: TextStyle(
            color: selected ? ink : mutedInk,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ],
    ),
  );
}
