import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/view_navigation.dart';
import '../../l10n/app_localizations.dart';
import '../../models/settings.dart';
import '../../models/survey.dart';
import 'number_format.dart';

/// Base class for editable data tables with sticky headers.
abstract class EditableDataTable<T> extends StatefulWidget {
  final List<T> data;
  final void Function(int index)? onInsertAbove;
  final void Function(int index)? onInsertBelow;

  /// Deletes the rows at the given indices
  final void Function(Set<int> indices)? onDelete;
  final VoidCallback? onAdd;

  /// Sets the comment of a row; an empty comment removes it
  final void Function(int index, String comment)? onCommentChanged;
  final bool editMode;

  /// Number of leading rows that are shown but cannot be edited, like the
  /// rows of other files in PocketTopo
  final int readOnlyRows;

  /// Shows a station in another view, offered in every row's menu
  final void Function(Point station, NavigationTarget target)? onShowStation;

  /// Stations the sketch shows, the only ones that can be shown in the
  /// outline and side view
  final Set<Point> sketchStations;

  /// Units lengths and angles are shown and edited in
  final LengthUnit lengthUnit;
  final AngleUnit angleUnit;

  const EditableDataTable({
    super.key,
    required this.data,
    this.onInsertAbove,
    this.onInsertBelow,
    this.onDelete,
    this.onAdd,
    this.onCommentChanged,
    this.editMode = false,
    this.readOnlyRows = 0,
    this.onShowStation,
    this.sketchStations = const {},
    this.lengthUnit = LengthUnit.meters,
    this.angleUnit = AngleUnit.degrees,
  });
}

/// Width of the last column, which shows a star for rows with a comment
const _commentColumnWidth = FixedColumnWidth(20);

/// Width of the first column in edit mode, which checks rows for bulk actions
const _checkColumnWidth = FixedColumnWidth(28);

/// Context menu value of the comment entry every table offers
const _commentMenuValue = 'comment';

/// Context menu values of the entries showing a station in another view
const _viewMenuValues = {
  'viewMap': NavigationTarget.map,
  'viewOutline': NavigationTarget.outline,
  'viewSideView': NavigationTarget.sideView,
};

/// Base state class for editable data tables.
abstract class EditableDataTableState<T, W extends EditableDataTable<T>>
    extends State<W> {
  int? _selectedIndex;

  /// The selected cell's column when a station cell is selected, or null
  /// when the whole row is selected
  int? _selectedCol;
  int? _editingRow;
  int? _editingCol;
  bool _wasSelectedBeforeTouch = false;

  /// Rows checked in edit mode, which bulk actions apply to
  final Set<int> _checkedRows = {};
  final ScrollController _scrollController = ScrollController();

  /// Marks the first cell of the row [selectRow] scrolls to
  final _scrollTargetKey = GlobalKey();
  int? _scrollTargetRow;

  bool isReadOnly(int index) => index < widget.readOnlyRows;

  @override
  void initState() {
    super.initState();
    _scrollToEnd();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// Keeps the end of the table, where new rows are added, in view
  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  /// Scrolls the row [selectRow] marked to the middle of the view. A row out
  /// of view is not built, so it first jumps to about where the row is: as
  /// rows are equally high, that is its share of the table's height.
  void _scrollToTarget(int index, {bool jump = true}) {
    final target = _scrollTargetKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(target, alignment: 0.5);
      return;
    }
    if (!jump || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    final height = position.maxScrollExtent + position.viewportDimension;
    _scrollController.jumpTo(
      (height * index / widget.data.length - position.viewportDimension / 2)
          .clamp(0, position.maxScrollExtent),
    );
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollToTarget(index, jump: false),
    );
  }

  @override
  void didUpdateWidget(W oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.data.length > oldWidget.data.length ||
        widget.readOnlyRows != oldWidget.readOnlyRows) {
      _scrollToEnd();
    }
    // Clear editing state when switching out of edit mode
    if (oldWidget.editMode && !widget.editMode) {
      _editingRow = null;
      _editingCol = null;
    }
    // Clear selection when switching to edit mode
    if (!oldWidget.editMode && widget.editMode) {
      _selectedIndex = null;
      _selectedCol = null;
    }
    // Checked rows only exist in edit mode, and their indices only keep
    // pointing at the same rows while rows are appended
    if (!widget.editMode ||
        widget.readOnlyRows != oldWidget.readOnlyRows ||
        widget.data.length < oldWidget.data.length) {
      _checkedRows.clear();
    }
  }

  /// Selects the whole row at [index] and scrolls it into view
  void selectRow(int index) {
    setState(() {
      _selectedIndex = index;
      _selectedCol = null;
      _editingRow = null;
      _editingCol = null;
      _scrollTargetRow = index;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToTarget(index));
  }

  void clearSelection() {
    setState(() {
      _selectedIndex = null;
      _selectedCol = null;
      _editingRow = null;
      _editingCol = null;
    });
  }

  /// Ends editing the cell at [row] and [col] when its edit is done, unless
  /// another cell is edited by then, which must stay so
  void _clearEditingOf(int row, int col) {
    if (_editingRow != row || _editingCol != col) return;
    setState(() {
      _editingRow = null;
      _editingCol = null;
    });
  }

  /// Build the header cells for this table.
  List<Widget> buildHeaderCells(AppLocalizations l10n);

  /// Build a data row for the given index and item.
  List<Widget> buildDataCells(int index, T item);

  /// The comment of a row, shown in the last column as in PocketTopo
  String? commentOf(T item);

  /// The station shown in the given column of a row, or null if the column
  /// holds no station or is empty.
  Point? stationAt(T item, int col);

  /// The station a row stands for
  Point rowStation(T item);

  /// Build context menu items for the given row. [station] is the station in
  /// the pressed cell, if any; station actions are only offered for it.
  List<PopupMenuEntry<String>> buildContextMenuItems(
    AppLocalizations l10n,
    int index,
    T item,
    Point? station,
  );

  /// Handle context menu selection.
  void handleContextMenuSelection(
    String? value,
    int index,
    T item,
    Point? station,
  );

  /// Buttons for bulk actions on the checked [rows] besides deleting them
  List<Widget> buildBulkActions(AppLocalizations l10n, Set<int> rows) =>
      const [];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Edit mode replaces the comment column, where comments cannot be
    // edited, with a column checking rows
    final headerCells = [
      if (widget.editMode) _buildCheckAllCell(),
      ...buildHeaderCells(l10n),
      // The comment column has no header, as in PocketTopo
      if (!widget.editMode) const SizedBox.shrink(),
    ];
    final columnWidths = widget.editMode
        ? {0: _checkColumnWidth}
        : {headerCells.length - 1: _commentColumnWidth};

    return Column(
      children: [
        // Sticky header
        Table(
          columnWidths: columnWidths,
          border: const TableBorder(verticalInside: BorderSide()),
          children: [
            TableRow(
              children: [
                for (final cell in headerCells)
                  TableCell(
                    verticalAlignment: cell is _RowCheckbox
                        ? TableCellVerticalAlignment.fill
                        : null,
                    child: cell,
                  ),
              ],
            ),
          ],
        ),
        const Divider(height: 1, thickness: 1),
        // Scrollable data rows. Large caves have thousands of rows, so only
        // those in view are built, each as a table of its own; the columns
        // line up as their widths do not depend on the cells. The rows are
        // all as high as the first, so the list knows where each one is
        // without laying out those before it.
        Expanded(
          child: CustomScrollView(
            controller: _scrollController,
            slivers: [
              if (widget.data.isNotEmpty)
                SliverPrototypeExtentList(
                  prototypeItem: _buildRowTable(
                    context,
                    l10n,
                    columnWidths,
                    0,
                    prototype: true,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) =>
                        _buildRowTable(context, l10n, columnWidths, i),
                    childCount: widget.data.length,
                  ),
                ),
              // Add row button
              if (widget.onAdd != null)
                SliverToBoxAdapter(child: _buildAddRow(context)),
            ],
          ),
        ),
        if (widget.editMode && _checkedRows.isNotEmpty)
          _buildBulkActionBar(context, l10n),
      ],
    );
  }

  /// Checks all editable rows, or unchecks them if all are checked
  Widget _buildCheckAllCell() {
    final editableRows = widget.data.length - widget.readOnlyRows;
    final checked = _checkedRows.isEmpty
        ? false
        : _checkedRows.length == editableRows
        ? true
        : null;
    return _RowCheckbox(
      value: checked,
      onChanged: editableRows == 0
          ? null
          : () => setState(() {
              if (checked == true) {
                _checkedRows.clear();
              } else {
                _checkedRows.addAll([
                  for (var i = widget.readOnlyRows; i < widget.data.length; i++)
                    i,
                ]);
              }
            }),
    );
  }

  Widget _buildBulkActionBar(BuildContext context, AppLocalizations l10n) {
    final rows = Set.of(_checkedRows);
    return Container(
      color: Theme.of(context).colorScheme.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: l10n.clearSelection,
            onPressed: () => setState(_checkedRows.clear),
          ),
          Expanded(child: Text(l10n.rowsSelected(rows.length))),
          ...buildBulkActions(l10n, rows),
          if (widget.onDelete != null)
            TextButton.icon(
              icon: const Icon(Icons.delete),
              label: Text(l10n.explorerDelete),
              onPressed: () {
                setState(_checkedRows.clear);
                widget.onDelete!(rows);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildAddRow(BuildContext context) {
    return InkWell(
      onTap: widget.onAdd,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: widget.data.isEmpty ? BorderSide.none : const BorderSide(),
          ),
        ),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Icon(
            Icons.add,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }

  /// Whether the row being built is the prototype, which is never edited
  bool _buildingPrototype = false;

  /// The row at [index] as a table of its own. A [prototype], only laid out
  /// to measure the row height, has no cell being edited, which would take
  /// the focus, and leaves out the key marking the row [selectRow] scrolls
  /// to, which must only be in the tree once.
  Widget _buildRowTable(
    BuildContext context,
    AppLocalizations l10n,
    Map<int, TableColumnWidth> columnWidths,
    int index, {
    bool prototype = false,
  }) {
    _buildingPrototype = prototype;
    try {
      return Table(
        columnWidths: columnWidths,
        border: TableBorder(
          top: index > 0 ? const BorderSide() : BorderSide.none,
          verticalInside: const BorderSide(),
        ),
        children: [
          _buildRow(
            context,
            l10n,
            index,
            widget.data[index],
            prototype: prototype,
          ),
        ],
      );
    } finally {
      _buildingPrototype = false;
    }
  }

  TableRow _buildRow(
    BuildContext context,
    AppLocalizations l10n,
    int index,
    T item, {
    bool prototype = false,
  }) {
    // Edit mode highlights checked rows instead of the selection
    final isRowSelected = widget.editMode
        ? _checkedRows.contains(index)
        : index == _selectedIndex && _selectedCol == null;
    final decoration = isRowSelected
        ? BoxDecoration(color: _selectionColor(context))
        : null;

    final cells = [
      ...buildDataCells(index, item),
      if (!widget.editMode) _CommentCell(hasComment: commentOf(item) != null),
    ];

    return TableRow(
      decoration: decoration,
      children: [
        if (widget.editMode)
          TableCell(
            verticalAlignment: TableCellVerticalAlignment.fill,
            child: isReadOnly(index)
                ? const SizedBox.shrink()
                : _RowCheckbox(
                    value: _checkedRows.contains(index),
                    onChanged: () => setState(() {
                      if (!_checkedRows.remove(index)) _checkedRows.add(index);
                    }),
                  ),
          ),
        for (var col = 0; col < cells.length; col++)
          _wrapCell(
            context,
            l10n,
            index,
            col,
            item,
            cells[col],
            isCommentColumn: !widget.editMode && col == cells.length - 1,
            isScrollTarget: !prototype && index == _scrollTargetRow && col == 0,
          ),
      ],
    );
  }

  /// Opens the comment of a row, editable unless the row is read-only.
  /// Read-only rows without a comment have nothing to show.
  Future<void> _openComment(int row, T item) async {
    final comment = commentOf(item);
    final readOnly = isReadOnly(row) || widget.onCommentChanged == null;
    if (readOnly && comment == null) return;

    final edited = await showDialog<String>(
      context: context,
      builder: (context) =>
          _CommentDialog(comment: comment ?? '', readOnly: readOnly),
    );
    if (edited == null || readOnly) return;
    if (edited.trim() == (comment ?? '')) return;
    widget.onCommentChanged!(row, edited);
  }

  Color _selectionColor(BuildContext context) =>
      Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5);

  TableCell _wrapCell(
    BuildContext context,
    AppLocalizations l10n,
    int row,
    int col,
    T item,
    Widget child, {
    required bool isCommentColumn,
    required bool isScrollTarget,
  }) {
    if (isReadOnly(row)) {
      child = Opacity(opacity: 0.5, child: child);
    }
    if (isScrollTarget) {
      child = KeyedSubtree(key: _scrollTargetKey, child: child);
    }

    if (widget.editMode) {
      // Edit mode: tap to edit cell, no selection or context menu
      if (isReadOnly(row)) return TableCell(child: child);
      return TableCell(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() {
              _editingRow = row;
              _editingCol = col;
            });
          },
          child: child,
        ),
      );
    }

    // Normal mode: tap to select/deselect, long-tap for context menu. A cell
    // showing a station selects just that cell, any other cell the row.
    final station = stationAt(item, col);
    final selectionCol = station != null ? col : null;
    final isCellSelected =
        row == _selectedIndex &&
        selectionCol != null &&
        _selectedCol == selectionCol;
    if (isCellSelected) {
      child = ColoredBox(color: _selectionColor(context), child: child);
    }

    return TableCell(
      // Stretch the highlight over the full row height, and let the comment
      // cell select the row even without a star in it
      verticalAlignment: isCellSelected || isCommentColumn
          ? TableCellVerticalAlignment.fill
          : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          // Remember if this was already selected, then select it
          _wasSelectedBeforeTouch =
              _selectedIndex == row && _selectedCol == selectionCol;
          setState(() {
            _selectedIndex = row;
            _selectedCol = selectionCol;
          });
        },
        onTap: () {
          // If it was already selected before touch, deselect it
          if (_wasSelectedBeforeTouch) {
            setState(() {
              _selectedIndex = null;
              _selectedCol = null;
            });
          }
        },
        onLongPressStart: (details) {
          // Show context menu (selection already made in onTapDown)
          final canOpenComment =
              commentOf(item) != null ||
              (!isReadOnly(row) && widget.onCommentChanged != null);
          // The pressed station cell's station, or else the row's
          final shownStation = station ?? rowStation(item);
          final inSketch = widget.sketchStations.contains(shownStation);
          final rowItems = [
            if (canOpenComment)
              PopupMenuItem(
                value: _commentMenuValue,
                child: Text('${l10n.comment}…'),
              ),
            ...buildContextMenuItems(l10n, row, item, station),
          ];
          final items = <PopupMenuEntry<String>>[
            ...rowItems,
            if (widget.onShowStation != null) ...[
              if (rowItems.isNotEmpty) const PopupMenuDivider(),
              PopupMenuItem(value: 'viewMap', child: Text(l10n.navigateToMap)),
              PopupMenuItem(
                value: 'viewOutline',
                enabled: inSketch,
                child: Text(l10n.navigateToOutline),
              ),
              PopupMenuItem(
                value: 'viewSideView',
                enabled: inSketch,
                child: Text(l10n.navigateToSideView),
              ),
            ],
          ];
          // A read-only row without a comment or trip has nothing to offer
          if (items.isEmpty) return;
          showMenu<String>(
            context: context,
            position: RelativeRect.fromLTRB(
              details.globalPosition.dx,
              details.globalPosition.dy,
              details.globalPosition.dx,
              details.globalPosition.dy,
            ),
            items: items,
          ).then((value) {
            if (value == _commentMenuValue) {
              _openComment(row, item);
            } else if (_viewMenuValues[value] case final target?) {
              widget.onShowStation!(shownStation, target);
            } else {
              handleContextMenuSelection(value, row, item, station);
            }
          });
        },
        child: child,
      ),
    );
  }

  bool isEditing(int row, int col) =>
      !_buildingPrototype && _editingRow == row && _editingCol == col;

  /// Whether the cells of a row are shown as text fields
  bool isEditable(int row) => widget.editMode && !isReadOnly(row);
}

// =============================================================================
// StretchesTable
// =============================================================================

class StretchesTable extends EditableDataTable<MeasuredDistance> {
  final void Function(int index, MeasuredDistance stretch)? onUpdate;
  final void Function(Point station)? onStartHere;
  final void Function(Point station)? onContinueHere;

  /// Switches the survey shot at an index between forward and backward
  final void Function(int index)? onFlipShot;

  /// Turns the cross section at an index into a survey shot
  final void Function(int index)? onToSurveyShot;

  /// PocketTopo's "Renumber" from the stretch at an index
  final void Function(int index)? onRenumber;

  /// Lets the user pick another trip for the stretches at the given indices
  final void Function(Set<int> indices)? onChangeTrip;

  /// Stations where "Continue Here" is offered: the last station of a series
  final Set<Point> seriesEnds;

  const StretchesTable({
    super.key,
    required super.data,
    super.onInsertAbove,
    super.onInsertBelow,
    super.onDelete,
    super.onAdd,
    super.onCommentChanged,
    super.editMode,
    super.readOnlyRows,
    super.onShowStation,
    super.sketchStations,
    super.lengthUnit,
    super.angleUnit,
    this.onUpdate,
    this.onStartHere,
    this.onContinueHere,
    this.onFlipShot,
    this.onToSurveyShot,
    this.onRenumber,
    this.onChangeTrip,
    this.seriesEnds = const {},
  });

  @override
  StretchesTableState createState() => StretchesTableState();
}

class StretchesTableState
    extends EditableDataTableState<MeasuredDistance, StretchesTable> {
  void _updateStretch(
    int index,
    MeasuredDistance current, {
    Point? from,
    Point? to,
    num? distance,
    num? azimut,
    num? inclination,
  }) {
    final updated = current.copyWith(
      from: from,
      to: to,
      distance: distance,
      azimut: azimut,
      inclination: inclination,
    );
    widget.onUpdate?.call(index, updated);
  }

  @override
  List<Widget> buildHeaderCells(AppLocalizations l10n) {
    return [
      _HeaderCell(text: l10n.columnFrom),
      _HeaderCell(text: l10n.columnTo),
      _HeaderCell(text: l10n.columnDistance),
      _HeaderCell(text: l10n.columnAzimuth),
      _HeaderCell(text: l10n.columnInclination),
    ];
  }

  @override
  List<Widget> buildDataCells(int index, MeasuredDistance stretch) {
    final length = widget.lengthUnit;
    final angle = widget.angleUnit;
    return [
      _PointCell(
        point: stretch.from,
        editable: isEditable(index),
        isEditing: isEditing(index, 0),
        onChanged: (p) => _updateStretch(index, stretch, from: p),
        onEditingComplete: () => _clearEditingOf(index, 0),
      ),
      _PointCell(
        point: stretch.to,
        editable: isEditable(index),
        isEditing: isEditing(index, 1),
        onChanged: (p) => _updateStretch(index, stretch, to: p),
        onEditingComplete: () => _clearEditingOf(index, 1),
      ),
      _NumberCell(
        value: length.fromMeters(stretch.distance),
        decimalPlaces: 2,
        editable: isEditable(index),
        isEditing: isEditing(index, 2),
        onChanged: (v) =>
            _updateStretch(index, stretch, distance: length.toMeters(v)),
        onEditingComplete: () => _clearEditingOf(index, 2),
      ),
      _NumberCell(
        value: angle.fromDegrees(stretch.azimut),
        decimalPlaces: 0,
        editable: isEditable(index),
        isEditing: isEditing(index, 3),
        onChanged: (v) =>
            _updateStretch(index, stretch, azimut: angle.toDegrees(v)),
        onEditingComplete: () => _clearEditingOf(index, 3),
      ),
      _NumberCell(
        value: angle.fromDegrees(stretch.inclination),
        signed: true,
        decimalPlaces: 0,
        editable: isEditable(index),
        isEditing: isEditing(index, 4),
        onChanged: (v) =>
            _updateStretch(index, stretch, inclination: angle.toDegrees(v)),
        onEditingComplete: () => _clearEditingOf(index, 4),
      ),
    ];
  }

  @override
  String? commentOf(MeasuredDistance item) => item.comment;

  @override
  Point? stationAt(MeasuredDistance item, int col) => switch (col) {
    0 => item.from,
    1 => item.to,
    _ => null,
  };

  @override
  Point rowStation(MeasuredDistance item) => item.station;

  @override
  List<PopupMenuEntry<String>> buildContextMenuItems(
    AppLocalizations l10n,
    int index,
    MeasuredDistance item,
    Point? station,
  ) {
    return [
      if (station != null)
        PopupMenuItem(value: 'startHere', child: Text(l10n.startHere)),
      if (station != null && widget.seriesEnds.contains(station))
        PopupMenuItem(value: 'continueHere', child: Text(l10n.continueHere)),
      if (!isReadOnly(index)) ...[
        if (widget.onChangeTrip != null)
          PopupMenuItem(value: 'trip', child: Text('${l10n.trip}…')),
        if (item.to != null && widget.onFlipShot != null)
          PopupMenuItem(value: 'flipShot', child: Text(l10n.flipShot)),
        if (item.to == null && widget.onToSurveyShot != null)
          PopupMenuItem(value: 'toSurveyShot', child: Text(l10n.toSurveyShot)),
        if (widget.onRenumber != null)
          PopupMenuItem(value: 'renumber', child: Text(l10n.renumber)),
        PopupMenuItem(value: 'insertAbove', child: Text(l10n.insertAbove)),
        PopupMenuItem(value: 'insertBelow', child: Text(l10n.insertBelow)),
        PopupMenuItem(value: 'delete', child: Text(l10n.explorerDelete)),
      ],
    ];
  }

  @override
  void handleContextMenuSelection(
    String? value,
    int index,
    MeasuredDistance item,
    Point? station,
  ) {
    switch (value) {
      case 'startHere':
        widget.onStartHere?.call(station!);
      case 'continueHere':
        widget.onContinueHere?.call(station!);
      case 'flipShot':
        widget.onFlipShot?.call(index);
      case 'toSurveyShot':
        widget.onToSurveyShot?.call(index);
      case 'renumber':
        widget.onRenumber?.call(index);
      case 'trip':
        widget.onChangeTrip?.call({index});
      case 'insertAbove':
        widget.onInsertAbove?.call(index);
      case 'insertBelow':
        widget.onInsertBelow?.call(index);
      case 'delete':
        widget.onDelete?.call({index});
    }
  }

  @override
  List<Widget> buildBulkActions(AppLocalizations l10n, Set<int> rows) => [
    if (widget.onChangeTrip != null)
      TextButton.icon(
        icon: const Icon(Icons.event),
        label: Text(l10n.setTrip),
        onPressed: () => widget.onChangeTrip!(rows),
      ),
  ];
}

// =============================================================================
// ReferencePointsTable
// =============================================================================

class ReferencePointsTable extends EditableDataTable<ReferencePoint> {
  final void Function(int index, ReferencePoint point)? onUpdate;
  final void Function(Point station)? onStartHere;

  /// Measures the device's position for the editable row at the index
  final void Function(int index)? onMeasurePosition;

  /// Whether East and North are longitude and latitude in degrees rather
  /// than metres. Either way they are shown in the unit of their coordinate
  /// system, not in the length unit, which only the altitude is shown in.
  final bool degrees;

  const ReferencePointsTable({
    super.key,
    required super.data,
    super.onInsertAbove,
    super.onInsertBelow,
    super.onDelete,
    super.onAdd,
    super.onCommentChanged,
    super.editMode,
    super.readOnlyRows,
    super.onShowStation,
    super.sketchStations,
    super.lengthUnit,
    this.onUpdate,
    this.onStartHere,
    this.onMeasurePosition,
    this.degrees = false,
  });

  @override
  ReferencePointsTableState createState() => ReferencePointsTableState();
}

class ReferencePointsTableState
    extends EditableDataTableState<ReferencePoint, ReferencePointsTable> {
  void _updatePoint(
    int index,
    ReferencePoint current, {
    Point? id,
    num? east,
    num? north,
    num? altitude,
  }) {
    final updated = current.copyWith(
      id: id,
      east: east,
      north: north,
      altitude: altitude,
    );
    widget.onUpdate?.call(index, updated);
  }

  @override
  List<Widget> buildHeaderCells(AppLocalizations l10n) {
    return [
      _HeaderCell(text: l10n.columnId),
      _HeaderCell(
        text: widget.degrees ? l10n.columnLongitude : l10n.columnEast,
      ),
      _HeaderCell(
        text: widget.degrees ? l10n.columnLatitude : l10n.columnNorth,
      ),
      _HeaderCell(text: l10n.columnAltitude),
    ];
  }

  @override
  List<Widget> buildDataCells(int index, ReferencePoint point) {
    final length = widget.lengthUnit;
    // Degrees get enough places for about 0.1 m
    final degrees = widget.degrees;
    return [
      _PointCell(
        point: point.id,
        editable: isEditable(index),
        isEditing: isEditing(index, 0),
        onChanged: (p) => _updatePoint(index, point, id: p),
        onEditingComplete: () => _clearEditingOf(index, 0),
      ),
      _NumberCell(
        value: point.east,
        signed: true,
        decimalPlaces: degrees ? 6 : null,
        editable: isEditable(index),
        isEditing: isEditing(index, 1),
        onChanged: (v) => _updatePoint(index, point, east: v),
        onEditingComplete: () => _clearEditingOf(index, 1),
      ),
      _NumberCell(
        value: point.north,
        signed: true,
        decimalPlaces: degrees ? 6 : null,
        editable: isEditable(index),
        isEditing: isEditing(index, 2),
        onChanged: (v) => _updatePoint(index, point, north: v),
        onEditingComplete: () => _clearEditingOf(index, 2),
      ),
      _NumberCell(
        value: length.fromMeters(point.altitude),
        signed: true,
        editable: isEditable(index),
        isEditing: isEditing(index, 3),
        onChanged: (v) =>
            _updatePoint(index, point, altitude: length.toMeters(v)),
        onEditingComplete: () => _clearEditingOf(index, 3),
      ),
    ];
  }

  @override
  String? commentOf(ReferencePoint item) => item.comment;

  @override
  Point? stationAt(ReferencePoint item, int col) => col == 0 ? item.id : null;

  @override
  Point rowStation(ReferencePoint item) => item.id;

  @override
  List<PopupMenuEntry<String>> buildContextMenuItems(
    AppLocalizations l10n,
    int index,
    ReferencePoint item,
    Point? station,
  ) {
    return [
      if (station != null)
        PopupMenuItem(value: 'startHere', child: Text(l10n.startHere)),
      if (!isReadOnly(index)) ...[
        if (widget.onMeasurePosition != null)
          PopupMenuItem(
            value: 'measurePosition',
            child: Text(l10n.measurePosition),
          ),
        PopupMenuItem(value: 'insertAbove', child: Text(l10n.insertAbove)),
        PopupMenuItem(value: 'insertBelow', child: Text(l10n.insertBelow)),
        PopupMenuItem(value: 'delete', child: Text(l10n.explorerDelete)),
      ],
    ];
  }

  @override
  void handleContextMenuSelection(
    String? value,
    int index,
    ReferencePoint item,
    Point? station,
  ) {
    switch (value) {
      case 'startHere':
        widget.onStartHere?.call(station!);
      case 'measurePosition':
        widget.onMeasurePosition?.call(index);
      case 'insertAbove':
        widget.onInsertAbove?.call(index);
      case 'insertBelow':
        widget.onInsertBelow?.call(index);
      case 'delete':
        widget.onDelete?.call({index});
    }
  }
}

// =============================================================================
// Cell Widgets
// =============================================================================

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// The checkbox of the first column in edit mode. A null [value] shows that
/// only some rows are checked.
///
/// Its cell must fill the row, so the checkbox takes the height of the text
/// instead of adding to it. Its box is scaled down to the size of the text,
/// and the whole cell toggles it, as the scaled box alone is hard to hit.
class _RowCheckbox extends StatelessWidget {
  const _RowCheckbox({required this.value, required this.onChanged});

  final bool? value;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onChanged,
      child: Transform.scale(
        scale: 0.75,
        child: Checkbox(
          value: value,
          tristate: value == null,
          visualDensity: const VisualDensity(
            horizontal: VisualDensity.minimumDensity,
            vertical: VisualDensity.minimumDensity,
          ),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onChanged: onChanged == null ? null : (_) => onChanged!(),
        ),
      ),
    );
  }
}

/// The last cell of a row: a star if the row has a comment
class _CommentCell extends StatelessWidget {
  const _CommentCell({required this.hasComment});

  final bool hasComment;

  @override
  Widget build(BuildContext context) {
    if (!hasComment) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        '*',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

/// Shows a row's comment and, unless [readOnly], lets it be edited. Pops the
/// edited text, or null when cancelled.
class _CommentDialog extends StatefulWidget {
  const _CommentDialog({required this.comment, required this.readOnly});

  final String comment;
  final bool readOnly;

  @override
  State<_CommentDialog> createState() => _CommentDialogState();
}

class _CommentDialogState extends State<_CommentDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.comment,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final materialL10n = MaterialLocalizations.of(context);

    return AlertDialog(
      title: Text(l10n.comment),
      content: TextField(
        controller: _controller,
        readOnly: widget.readOnly,
        autofocus: !widget.readOnly,
        minLines: 1,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
      ),
      actions: widget.readOnly
          ? [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(materialL10n.closeButtonLabel),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, _controller.text),
                child: Text(materialL10n.okButtonLabel),
              ),
            ],
    );
  }
}

/// The box of a cell shown as a text field in edit mode, so editable cells
/// stand out. It takes the place of a plain cell's padding, keeping the row
/// height: 2 pixels margin, 1 pixel border, 1 pixel padding.
class _FieldBox extends StatelessWidget {
  const _FieldBox({required this.isEditing, required this.child});

  final bool isEditing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.all(2),
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        color: isEditing ? colors.primaryContainer : null,
        border: Border.all(color: isEditing ? colors.primary : colors.outline),
        borderRadius: BorderRadius.circular(4),
      ),
      child: child,
    );
  }
}

/// Applies a cell's edit when the user taps outside of it. Touch screens keep
/// the focus on taps elsewhere, so the cell unfocuses itself, but only on a
/// tap: a pointer that moves, as when scrolling the table, keeps the edit open.
mixin _UnfocusOnTapOutside<T extends StatefulWidget> on State<T> {
  FocusNode get focusNode;

  /// Where each pointer outside the cell went down
  final Map<int, Offset> _downOutside = {};

  void onTapOutside(PointerDownEvent event) =>
      _downOutside[event.pointer] = event.position;

  void onTapUpOutside(PointerUpEvent event) {
    final down = _downOutside.remove(event.pointer);
    if (down != null && (event.position - down).distance < kTouchSlop) {
      focusNode.unfocus();
    }
  }
}

class _PointCell extends StatefulWidget {
  final Point? point;

  /// Whether the cell is shown as a text field, as in edit mode
  final bool editable;
  final bool isEditing;
  final void Function(Point?)? onChanged;
  final VoidCallback? onEditingComplete;

  const _PointCell({
    required this.point,
    this.editable = false,
    this.isEditing = false,
    this.onChanged,
    this.onEditingComplete,
  });

  @override
  State<_PointCell> createState() => _PointCellState();
}

class _PointCellState extends State<_PointCell>
    with _UnfocusOnTapOutside<_PointCell> {
  late TextEditingController _controller;
  late FocusNode _focusNode;

  @override
  FocusNode get focusNode => _focusNode;

  String _pointToString(Point? point) => point?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _pointToString(widget.point));
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(_PointCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.point != widget.point && !_focusNode.hasFocus) {
      _controller.text = _pointToString(widget.point);
    }
    if (widget.isEditing && !oldWidget.isEditing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _focusNode.requestFocus();
        _controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _controller.text.length,
        );
      });
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      _saveValue();
      widget.onEditingComplete?.call();
    }
  }

  void _saveValue() {
    final value = _controller.text.trim();
    // Empty input means no destination (splay shot)
    if (value.isEmpty) {
      widget.onChanged?.call(null);
      return;
    }
    final parts = value.split('.');
    if (parts.length == 2) {
      final corridor = num.tryParse(parts[0]);
      final point = num.tryParse(parts[1]);
      if (corridor != null && point != null) {
        widget.onChanged?.call(Point(corridor, point));
        return;
      }
    }
    _controller.text = _pointToString(widget.point);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isEditing) {
      final text = Text(
        _pointToString(widget.point),
        style: Theme.of(context).textTheme.bodySmall,
      );
      if (widget.editable) return _FieldBox(isEditing: false, child: text);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: text,
      );
    }

    return _FieldBox(
      isEditing: true,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        style: Theme.of(context).textTheme.bodySmall,
        decoration: const InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
        ),
        onSubmitted: (_) => _focusNode.unfocus(),
        onTapOutside: onTapOutside,
        onTapUpOutside: onTapUpOutside,
      ),
    );
  }
}

class _NumberCell extends StatefulWidget {
  final num value;
  final bool signed;
  final int? decimalPlaces;

  /// Whether the cell is shown as a text field, as in edit mode
  final bool editable;
  final bool isEditing;
  final void Function(num)? onChanged;
  final VoidCallback? onEditingComplete;

  const _NumberCell({
    required this.value,
    this.signed = false,
    this.decimalPlaces,
    this.editable = false,
    this.isEditing = false,
    this.onChanged,
    this.onEditingComplete,
  });

  @override
  State<_NumberCell> createState() => _NumberCellState();
}

class _NumberCellState extends State<_NumberCell>
    with _UnfocusOnTapOutside<_NumberCell> {
  late TextEditingController _controller;
  late FocusNode _focusNode;

  @override
  FocusNode get focusNode => _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formatValue(widget.value));
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(_NumberCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focusNode.hasFocus) {
      _controller.text = _formatValue(widget.value);
    }
    if (widget.isEditing && !oldWidget.isEditing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _focusNode.requestFocus();
        _controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _controller.text.length,
        );
      });
    }
  }

  String _formatValue(num value) =>
      formatNumber(value, decimals: widget.decimalPlaces);

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      _saveValue();
      widget.onEditingComplete?.call();
    }
  }

  void _saveValue() {
    // The shown value is rounded and possibly converted to another unit, so
    // saving it unchanged would alter the stored value
    if (_controller.text == _formatValue(widget.value)) return;
    final parsed = num.tryParse(_controller.text);
    if (parsed != null) {
      widget.onChanged?.call(parsed);
    } else {
      _controller.text = _formatValue(widget.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isEditing) {
      final text = Text(
        _formatValue(widget.value),
        style: Theme.of(context).textTheme.bodySmall,
      );
      if (widget.editable) return _FieldBox(isEditing: false, child: text);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: text,
      );
    }

    return _FieldBox(
      isEditing: true,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        style: Theme.of(context).textTheme.bodySmall,
        decoration: const InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
        ),
        keyboardType: TextInputType.numberWithOptions(
          decimal: true,
          signed: widget.signed,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            widget.signed ? RegExp(r'^-?\d*\.?\d*') : RegExp(r'^\d*\.?\d*'),
          ),
        ],
        onSubmitted: (_) => _focusNode.unfocus(),
        onTapOutside: onTapOutside,
        onTapUpOutside: onTapUpOutside,
      ),
    );
  }
}
