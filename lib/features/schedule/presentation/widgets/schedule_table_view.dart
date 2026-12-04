import 'package:flutter/material.dart';

import '../../domain/schedule_day.dart';
import '../../domain/shift_assignment.dart';

class ScheduleTableView extends StatefulWidget {
  const ScheduleTableView({
    required this.days,
    required this.assignmentsFor,
    super.key,
    this.initialZoom = 1,
    this.onZoomChanged,
  }) : assert(initialZoom >= 0.75 && initialZoom <= 1.75);

  final List<ScheduleDay> days;
  final List<ShiftAssignment> Function(ScheduleDay day) assignmentsFor;
  final double initialZoom;
  final ValueChanged<double>? onZoomChanged;

  @override
  State<ScheduleTableView> createState() => _ScheduleTableViewState();
}

class _ScheduleTableViewState extends State<ScheduleTableView> {
  final ScrollController _headerScrollController = ScrollController();
  final Map<int, ScrollController> _rowScrollControllers = {};
  bool _synchronizingHorizontalScroll = false;
  late double _zoom = widget.initialZoom;

  @override
  void initState() {
    super.initState();
    _headerScrollController.addListener(_syncHeaderToRows);
  }

  @override
  void didUpdateWidget(covariant ScheduleTableView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialZoom != widget.initialZoom) {
      _zoom = widget.initialZoom;
    }
  }

  @override
  void dispose() {
    _headerScrollController
      ..removeListener(_syncHeaderToRows)
      ..dispose();
    for (final controller in _rowScrollControllers.values) {
      controller.dispose();
    }
    _rowScrollControllers.clear();
    super.dispose();
  }

  ScrollController _scrollControllerForRow(int index) =>
      _rowScrollControllers.putIfAbsent(index, () {
        final controller = ScrollController();
        controller.addListener(() => _syncRowToHeader(controller));
        return controller;
      });

  void _syncHeaderToRows() {
    if (_synchronizingHorizontalScroll || !_headerScrollController.hasClients) {
      return;
    }
    _synchronizingHorizontalScroll = true;
    final offset = _headerScrollController.offset;
    for (final controller in _rowScrollControllers.values) {
      _jumpToOffset(controller, offset);
    }
    _synchronizingHorizontalScroll = false;
  }

  void _syncRowToHeader(ScrollController source) {
    if (_synchronizingHorizontalScroll || !source.hasClients) return;
    _synchronizingHorizontalScroll = true;
    final offset = source.offset;
    _jumpToOffset(_headerScrollController, offset);
    for (final controller in _rowScrollControllers.values) {
      if (!identical(controller, source)) _jumpToOffset(controller, offset);
    }
    _synchronizingHorizontalScroll = false;
  }

  void _jumpToOffset(ScrollController controller, double offset) {
    if (!controller.hasClients) return;
    final targetOffset = offset
        .clamp(0.0, controller.position.maxScrollExtent)
        .toDouble();
    if ((controller.offset - targetOffset).abs() >= 0.5) {
      controller.jumpTo(targetOffset);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.days.isEmpty) {
      return const Center(child: Text('No schedule days available.'));
    }

    final rows = <_ScheduleTableRow>[];
    for (final day in widget.days) {
      final assignments = widget.assignmentsFor(day);
      if (assignments.isEmpty) {
        rows.add(
          _ScheduleTableRow(
            date: MaterialLocalizations.of(context).formatMediumDate(day.date),
            employee: '—',
            shift: '—',
            location: '—',
          ),
        );
      } else {
        for (final assignment in assignments) {
          rows.add(
            _ScheduleTableRow(
              date: MaterialLocalizations.of(context).formatMediumDate(day.date),
              employee: assignment.employee.displayName,
              shift: '${assignment.shift.code} · ${assignment.shift.name}',
              location: assignment.location ?? '—',
            ),
          );
        }
      }
    }
    if (rows.isEmpty) {
      return const Center(child: Text('No schedule days available.'));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final employeeWidth = 168.0 * _zoom;
        final dateWidth = 136.0 * _zoom;
        final shiftWidth = 220.0 * _zoom;
        final locationWidth = 180.0 * _zoom;
        final scrollableWidth = dateWidth + shiftWidth + locationWidth;
        final rowHeight = 56.0 * _zoom;
        final headerColor = Theme.of(context).colorScheme.surfaceContainerHighest;
        final borderColor = Theme.of(context).dividerColor;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  const Icon(Icons.zoom_out_rounded, size: 18),
                  SizedBox(
                    width: constraints.maxWidth < 480 ? 112 : 148,
                    child: Slider(
                      key: const ValueKey('schedule-table-zoom'),
                      value: _zoom,
                      min: 0.75,
                      max: 1.75,
                      divisions: 8,
                      label: '${(_zoom * 100).round()}%',
                      onChanged: (value) {
                        setState(() => _zoom = value);
                        widget.onZoomChanged?.call(value);
                      },
                    ),
                  ),
                  const Icon(Icons.zoom_in_rounded, size: 18),
                  Text('${(_zoom * 100).round()}%'),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                SizedBox(
                  key: const ValueKey('schedule-table-frozen-employee-header'),
                  width: employeeWidth,
                  height: 48,
                  child: _TableHeaderCell(
                    label: 'Employee',
                    color: headerColor,
                    borderColor: borderColor,
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    key: const ValueKey('schedule-table-header-scroll'),
                    controller: _headerScrollController,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: scrollableWidth,
                      height: 48,
                      child: Row(
                        children: [
                          _TableHeaderCell(
                            label: 'Date',
                            width: dateWidth,
                            color: headerColor,
                            borderColor: borderColor,
                          ),
                          _TableHeaderCell(
                            label: 'Shift',
                            width: shiftWidth,
                            color: headerColor,
                            borderColor: borderColor,
                          ),
                          _TableHeaderCell(
                            label: 'Location',
                            width: locationWidth,
                            color: headerColor,
                            borderColor: borderColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Divider(height: 1, color: borderColor),
            Expanded(
              child: ListView.builder(
                key: const ValueKey('schedule-table-body'),
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  final background = index.isEven
                      ? Theme.of(context).colorScheme.surface
                      : Theme.of(context).colorScheme.surfaceContainerLow;
                  return Row(
                    children: [
                      SizedBox(
                        width: employeeWidth,
                        height: rowHeight,
                        child: _TableBodyCell(
                          value: row.employee,
                          background: background,
                          borderColor: borderColor,
                          emphasized: row.employee != '—',
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          key: ValueKey('schedule-table-row-scroll-$index'),
                          controller: _scrollControllerForRow(index),
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: scrollableWidth,
                            height: rowHeight,
                            child: Row(
                              children: [
                                _TableBodyCell(
                                  value: row.date,
                                  width: dateWidth,
                                  background: background,
                                  borderColor: borderColor,
                                ),
                                _TableBodyCell(
                                  value: row.shift,
                                  width: shiftWidth,
                                  background: background,
                                  borderColor: borderColor,
                                ),
                                _TableBodyCell(
                                  value: row.location,
                                  width: locationWidth,
                                  background: background,
                                  borderColor: borderColor,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ScheduleTableRow {
  const _ScheduleTableRow({
    required this.date,
    required this.employee,
    required this.shift,
    required this.location,
  });

  final String date;
  final String employee;
  final String shift;
  final String location;
}

class _TableHeaderCell extends StatelessWidget {
  const _TableHeaderCell({
    required this.label,
    required this.color,
    required this.borderColor,
    this.width,
  });

  final String label;
  final Color color;
  final Color borderColor;
  final double? width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 48,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: color,
        border: Border(
          right: BorderSide(color: borderColor),
          bottom: BorderSide(color: borderColor),
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _TableBodyCell extends StatelessWidget {
  const _TableBodyCell({
    required this.value,
    required this.background,
    required this.borderColor,
    this.width,
    this.emphasized = false,
  });

  final String value;
  final Color background;
  final Color borderColor;
  final double? width;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: double.infinity,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: background,
        border: Border(
          right: BorderSide(color: borderColor),
          bottom: BorderSide(color: borderColor),
        ),
      ),
      child: Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: emphasized
            ? Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              )
            : null,
      ),
    );
  }
}
