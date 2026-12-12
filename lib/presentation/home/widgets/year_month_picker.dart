import 'package:flutter/material.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/l10n/app_strings.dart';

/// 年月快速选择器：点日历上方的年月标题弹出，**单独一个弹窗**，纵向布局：
///
/// - 顶部：当前选中年月大字标题（如 2026年12月）；
/// - 年份：滚轮上下滚动，前后各 10 年（共 21 年），当前年高亮；
/// - 月份：3×4 网格点选，当前月高亮；
/// - 手动输入：年份、月份两个输入框并排、左右对齐；
/// - 底部：取消 / 确定。全部元素左右边距统一对齐、间距一致。
///
/// 手动输入校验：年份 1900~2100、月份 1~12；只填了一项时，另一项
/// 用滚轮/点选的当前值补齐；填错了在框下红字提示、不关闭、不崩溃。
Future<DateTime?> showYearMonthPicker(BuildContext context, DateTime initial) {
  return showDialog<DateTime>(
    context: context,
    barrierDismissible: true,
    builder: (context) => _YearMonthPickerDialog(initial: initial),
  );
}

/// 校验手动输入的年月；合法返回 DateTime(年, 月, 1)，否则返回 null。
DateTime? parseYearMonth(String yearText, String monthText) {
  final year = int.tryParse(yearText.trim());
  final month = int.tryParse(monthText.trim());
  if (year == null || month == null) return null;
  if (year < 1900 || year > 2100) return null;
  if (month < 1 || month > 12) return null;
  return DateTime(year, month, 1);
}

class _YearMonthPickerDialog extends StatefulWidget {
  const _YearMonthPickerDialog({required this.initial});

  final DateTime initial;

  @override
  State<_YearMonthPickerDialog> createState() => _YearMonthPickerDialogState();
}

class _YearMonthPickerDialogState extends State<_YearMonthPickerDialog> {
  static const int _yearSpan = 10;

  late int _year;
  late int _month;
  late final FixedExtentScrollController _yearController;
  final _yearInput = TextEditingController();
  final _monthInput = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _year = widget.initial.year;
    _month = widget.initial.month;
    _yearController = FixedExtentScrollController(initialItem: _yearSpan);
    _yearInput.text = '$_year';
    _monthInput.text = '$_month';
  }

  @override
  void dispose() {
    _yearController.dispose();
    _yearInput.dispose();
    _monthInput.dispose();
    super.dispose();
  }

  List<int> get _years => List.generate(
      _yearSpan * 2 + 1, (i) => widget.initial.year - _yearSpan + i);

  void _confirm() {
    final typedYear = _yearInput.text.trim();
    final typedMonth = _monthInput.text.trim();
    // 两格都空着：直接用滚轮/点选的值；只填了一格：空的那格用当前值补齐；
    // 填了但非法：红字提示、不关闭。
    if (typedYear.isEmpty && typedMonth.isEmpty) {
      Navigator.of(context).pop(DateTime(_year, _month, 1));
      return;
    }
    final year = typedYear.isEmpty ? _year : int.tryParse(typedYear);
    final month = typedMonth.isEmpty ? _month : int.tryParse(typedMonth);
    if (year == null ||
        month == null ||
        year < 1900 ||
        year > 2100 ||
        month < 1 ||
        month > 12) {
      setState(() => _error = AppStrings.of(context).yearMonthRangeError);
      return;
    }
    Navigator.of(context).pop(DateTime(year, month, 1));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final secondary = theme.textTheme.bodySmall?.color;
    // 玻璃对话框：AlertDialog 本体透明、无阴影，面色与圆角由外层
    // GlassPanel 提供（圆角与主题 dialog 一致）；年份滚轮画在滤镜
    // 之上，保持清晰，背后页面静止，单层模糊不会闪烁。
    return GlassPanel(
      borderRadius: BorderRadius.circular(AppTheme.radiusDialog),
      child: AlertDialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusDialog),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.pickYearMonth, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 8),
            // 当前选中：大字标题。
            Text(
              s.formatYearMonthLong(_year, _month),
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: primary,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                _sectionLabel(context, s.year),
                const SizedBox(height: 8),
                // 年份滚轮：前后各 10 年。
                SizedBox(
                  height: 150,
                  child: ListWheelScrollView.useDelegate(
                    controller: _yearController,
                    itemExtent: 50,
                    diameterRatio: 1.4,
                    perspective: 0.003,
                    physics: const FixedExtentScrollPhysics(),
                    onSelectedItemChanged: (index) {
                      setState(() {
                        _year = _years[index];
                        _yearInput.text = '$_year';
                        _error = null;
                      });
                    },
                    childDelegate: ListWheelChildBuilderDelegate(
                      builder: (context, index) {
                        if (index < 0 || index >= _years.length) return null;
                        final year = _years[index];
                        final selected = year == _year;
                        return Center(
                          child: Text(
                            '$year',
                            style: TextStyle(
                              fontSize: selected ? 22 : 16,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w400,
                              color: selected
                                  ? primary
                                  : theme.textTheme.bodyLarge?.color,
                            ),
                          ),
                        );
                      },
                      childCount: _years.length,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                _sectionLabel(context, s.month),
                const SizedBox(height: 8),
                // 月份点选：3×4 网格。
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.9,
                  ),
                  itemCount: 12,
                  itemBuilder: (context, index) {
                    final m = index + 1;
                    final selected = m == _month;
                    return InkWell(
                      onTap: () {
                        setState(() {
                          _month = m;
                          _monthInput.text = '$m';
                          _error = null;
                        });
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        decoration: BoxDecoration(
                          color: selected
                              ? primary.withOpacity(0.14)
                              : theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected ? primary : theme.dividerColor,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          s.monthLabel(m),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w400,
                            color: selected
                                ? primary
                                : theme.textTheme.bodyLarge?.color,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 20),
                _sectionLabel(context, s.manualInput),
                const SizedBox(height: 8),
                // 手动输入：年份 + 月份并排、对齐。
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _yearInput,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: s.year,
                          hintText: s.yearHint,
                        ),
                        onChanged: (_) => setState(() => _error = null),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _monthInput,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: s.month,
                          hintText: '1~12',
                        ),
                        onChanged: (_) => setState(() => _error = null),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 18,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error ?? s.manualInputHint,
                      style: TextStyle(
                        fontSize: 12,
                        color: _error == null
                            ? secondary
                            : theme.colorScheme.error,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: _confirm,
            child: Text(s.confirm),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).textTheme.bodySmall?.color,
      ),
    );
  }
}
