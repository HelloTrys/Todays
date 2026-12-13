import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/core/theme/motion.dart';
import 'package:todays/domain/entities/diary_entry.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/presentation/home/widgets/diary_card.dart';

/// 日记搜索：标题/正文关键词 + 标签 + 心情 + 日期范围。
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  /// 导航栏玻璃开关：结果 ListView 滚动越过阈值后才挂载 BackdropFilter。
  final _glass = ScrollGlass();

  final _keywordController = TextEditingController();
  final Set<String> _selectedTags = {};
  String? _selectedMoodId;
  DateTime? _start;
  DateTime? _end;
  List<DiaryEntry>? _results;
  bool _searching = false;

  @override
  void dispose() {
    _glass.dispose();
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() => _searching = true);
    try {
      final repo = ref.read(diaryRepositoryProvider);
      final results = await repo.searchEntries(
        keyword: _keywordController.text.trim().isEmpty
            ? null
            : _keywordController.text.trim(),
        tagNames: _selectedTags.isEmpty ? null : _selectedTags.toList(),
        moodTypeId: _selectedMoodId,
        start: _start,
        end: _end,
      );
      if (mounted) setState(() => _results = results);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final tagsAsync = ref.watch(allTagsProvider);
    final moodTypesAsync = ref.watch(moodTypesProvider);
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(s.search),
        flexibleSpace: NavGlassBackground(scrolled: _glass.scrolled),
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(AppTheme.paddingPage,
                AppTheme.topInsetWithAppBar(context), AppTheme.paddingPage, 0),
            child: TextField(
              controller: _keywordController,
              decoration: InputDecoration(
                hintText: s.searchHint,
                prefixIcon: const Icon(Icons.search),
              ),
              onSubmitted: (_) => _search(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _start ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setState(() => _start = picked);
                      }
                    },
                    child: Text(
                        _start == null ? s.startDate : s.formatShort(_start!)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _end ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setState(() => _end = picked);
                      }
                    },
                    child:
                        Text(_end == null ? s.endDate : s.formatShort(_end!)),
                  ),
                ),
              ],
            ),
          ),
          tagsAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (tags) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tags.map((tag) {
                  final selected = _selectedTags.contains(tag.name);
                  return FilterChip(
                    label: Text(tag.name),
                    selected: selected,
                    onSelected: (v) {
                      setState(() {
                        if (v) {
                          _selectedTags.add(tag.name);
                        } else {
                          _selectedTags.remove(tag.name);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ),
          ),
          moodTypesAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (types) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: types.map((type) {
                  final def = Moods.byId(type.id);
                  final selected = _selectedMoodId == type.id;
                  return ChoiceChip(
                    label: Text(def != null ? s.moodName(def.id) : type.name),
                    selected: selected,
                    onSelected: (_) {
                      setState(
                          () => _selectedMoodId = selected ? null : type.id);
                    },
                  );
                }).toList(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _searching ? null : _search,
                child: Text(s.search),
              ),
            ),
          ),
          Expanded(
            child: _searching
                ? const DiaryListSkeleton(topPadding: 0)
                : _results == null
                    ? Center(child: Text(s.searchPrompt))
                    : _results!.isEmpty
                        ? Center(child: Text(s.searchNoResult))
                        : ListView.builder(
                            controller: _glass.controller,
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                            itemCount: _results!.length,
                            itemBuilder: (context, index) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: EntranceItem(
                                itemKey: 'search-${_results![index].id}',
                                index: index,
                                child: DiaryCard(entry: _results![index]),
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
