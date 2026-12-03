/// Width thresholds shared by the adaptive workspace shell and its tests.
class WorkspaceLayoutBreakpoints {
  const WorkspaceLayoutBreakpoints._();

  static const compactAppBarWidth = 680.0;
  static const compactNavigationWidth = 760.0;

  static bool useCompactAppBar(double availableWidth) =>
      availableWidth < compactAppBarWidth;

  static bool useHorizontalNavigation(double availableWidth) =>
      availableWidth < compactNavigationWidth;
}
