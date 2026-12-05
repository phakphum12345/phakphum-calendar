import 'package:flutter/material.dart';

import '../controllers/schedule_controller.dart';
import 'legend.dart';
import 'month_header.dart';
import 'schedule_filters.dart';
import 'schedule_statistics_panel.dart';

class ScheduleViewScaffold extends StatelessWidget {
  const ScheduleViewScaffold({
    required this.title,
    required this.controller,
    required this.child,
    super.key,
    this.viewSelector,
    this.periodHeader,
    this.showStatistics = true,
    this.showFilters = true,
    this.showLegend = true,
    this.focusMode = false,
    this.expandChild = false,
    this.appBarActions = const [],
  });

  final String title;
  final ScheduleController controller;
  final Widget child;
  final Widget? viewSelector;
  final Widget? periodHeader;
  final bool showStatistics;
  final bool showFilters;
  final bool showLegend;
  final bool focusMode;
  final bool expandChild;
  final List<Widget> appBarActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(title, style: theme.textTheme.titleLarge),
        centerTitle: false,
        scrolledUnderElevation: 1,
        actions: appBarActions,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Keep the schedule close to the screen edges. The roster is the
          // primary workspace, so it must not be constrained to a desktop
          // content width.
          final horizontalPadding = constraints.maxWidth < 600 ? 4.0 : 12.0;
          if (expandChild) {
            final headerHeight = focusMode
                ? 112.0
                : (constraints.maxHeight * 0.38)
                    .clamp(112.0, 300.0)
                    .toDouble();
            return Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                4,
                horizontalPadding,
                8,
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: headerHeight,
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        Card(
                          clipBehavior: Clip.antiAlias,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: constraints.maxWidth < 600 ? 8 : 16,
                              vertical: 8,
                            ),
                            child: Column(
                              children: [
                                periodHeader ??
                                    MonthHeader(
                                      month: controller.currentMonth,
                                      onPrevious: controller.previousMonth,
                                      onNext: controller.nextMonth,
                                    ),
                                if (viewSelector != null) ...[
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.center,
                                    child: viewSelector!,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (showFilters && !focusMode)
                          _CollapsibleSection(
                            title: 'Filters',
                            icon: Icons.filter_list_rounded,
                            child: ScheduleFilters(controller: controller),
                          ),
                        if (showStatistics && !focusMode)
                          _CollapsibleSection(
                            title: 'Statistics',
                            icon: Icons.analytics_outlined,
                            child: ScheduleStatisticsPanel(
                              statistics: controller.statistics,
                            ),
                          ),
                        if (showLegend && !focusMode)
                          _CollapsibleSection(
                            title: 'Shift legend',
                            icon: Icons.palette_outlined,
                            child: Legend(shifts: controller.shifts),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: EdgeInsets.all(
                          constraints.maxWidth < 600 ? 4 : 10,
                        ),
                        child: child,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              8,
              horizontalPadding,
              16,
            ),
            children: [
              Card(
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: constraints.maxWidth < 600 ? 8 : 16,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      periodHeader ??
                          MonthHeader(
                            month: controller.currentMonth,
                            onPrevious: controller.previousMonth,
                            onNext: controller.nextMonth,
                          ),
                      if (viewSelector != null) ...[
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.center,
                          child: viewSelector!,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              if (showFilters && !focusMode)
                _CollapsibleSection(
                  title: 'Filters',
                  icon: Icons.filter_list_rounded,
                  child: ScheduleFilters(controller: controller),
                ),
              if (showStatistics && !focusMode)
                _CollapsibleSection(
                  title: 'Statistics',
                  icon: Icons.analytics_outlined,
                  child: ScheduleStatisticsPanel(
                    statistics: controller.statistics,
                  ),
                ),
              const SizedBox(height: 6),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: EdgeInsets.all(
                    constraints.maxWidth < 600 ? 4 : 10,
                  ),
                  child: child,
                ),
              ),
              const SizedBox(height: 6),
              if (showLegend && !focusMode)
                _CollapsibleSection(
                  title: 'Shift legend',
                  icon: Icons.palette_outlined,
                  child: Legend(shifts: controller.shifts),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _CollapsibleSection extends StatelessWidget {
  const _CollapsibleSection({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: false,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        leading: Icon(icon, size: 20, color: theme.colorScheme.primary),
        title: Text(title, style: theme.textTheme.titleSmall),
        children: [child],
      ),
    );
  }
}
