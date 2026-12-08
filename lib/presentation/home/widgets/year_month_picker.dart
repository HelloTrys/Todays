import 'package:flutter/material.dart';

/// 年月快速选择器：点日历上方的年月标题弹出。
///
/// - 年份：滚轮上下滚动，前后各 10 年（共 21 年），当前年高亮；
/// - 月份：1~12 点选，当前月高亮；
/// - 手动输入：年份、月份两个输入框，点确定时校验，非法不关闭
///   并在框下给红字提示，不会崩溃；
/// - 样式：不透明纯色弹窗，与 App 主题一致。
Future<DateTime?> showYearMonthPicker(
    BuildContext context, DateTime initial) {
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
    _yearController =
        FixedExtentScrollController(initialItem: _yearSpan);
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
    if (typedYear.isNotEmpty || typedMonth.isNotEmpty) {
      final parsed = parseYearMonth(typedYear, typedMonth);
      if (parsed == null) {
        setState(() => _error = '年份填 1900~2100，月份填 1~12');
        return;
      }
      Navigator.of(context).pop(parsed);
      return;
    }
    Navigator.of(context).pop(DateTime(_year, _month, 1));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final secondary = theme.textTheme.bodySmall?.color;
    return AlertDialog(
      title: const Text('选择年月'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 216,
              child: Row(
                children: [
                  // 年份滚轮：前后各 10 年
                  SizedBox(
                    width: 96,
                    child: ListWheelScrollView.useDelegate(
                      controller: _yearController,
                      itemExtent: 44,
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
                          if (index < 0 || index >= _years.length) {
                            return null;
                          }
                          final year = _years[index];
                          final selected = year == _year;
                          return Center(
                            child: Text(
                              '$year',
                              style: TextStyle(
                                fontSize: selected ? 18 : 15,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w400,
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
                  const SizedBox(width: 8),
                  // 月份点选：1~12
                  Expanded(
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.6,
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
                                color: selected
                                    ? primary
                                    : theme.dividerColor,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '$m月',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: selected
                                    ? primary
                                    : theme.textTheme.bodyLarge?.color,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // 手动输入：年份 + 月份
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _yearInput,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '年份',
                      hintText: '如 2026',
                    ),
                    onChanged: (_) => setState(() => _error = null),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _monthInput,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '月份',
                      hintText: '1~12',
                    ),
                    onChanged: (_) => setState(() => _error = null),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: TextStyle(
                    fontSize: 13,
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '也可直接输入年份和月份，点确定跳转',
                  style: TextStyle(fontSize: 12, color: secondary),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _confirm,
          child: const Text('确定'),
        ),
      ],
    );
  }
}
