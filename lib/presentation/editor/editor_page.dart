import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/application/providers/entitlement_providers.dart';
import 'package:todays/domain/entities/diary_entry.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/presentation/subscription/paywall_page.dart';

/// 新增 / 编辑日记页。
///
/// - 默认使用首页选中的日期，可修改（支持补录历史日记）；
/// - 心情选择：当天已有心情时不自动覆盖，只在用户主动选择时修改；
/// - 草稿自动保存（写 app_settings，键 draft_<yyyy-MM-dd>），打开编辑页时恢复；
/// - 图片：从相册多选，存应用私有目录；标签：多选 + 自定义新增。
class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key, required this.initialDate, this.editingEntry});

  final DateTime initialDate;
  final DiaryEntry? editingEntry;

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  late DateTime _entryDate;
  String? _selectedMoodId;
  final Set<String> _selectedTags = {};
  final List<String> _imagePaths = [];
  Timer? _draftTimer;
  bool _saving = false;

  /// 导航栏玻璃开关：ListView 滚动越过阈值后才挂载 BackdropFilter。
  final _glass = ScrollGlass();

  bool get _isEditing => widget.editingEntry != null;

  String get _draftKey =>
      'draft_${DateUtils2.dateKey(_entryDate)}${_isEditing ? '_${widget.editingEntry!.id}' : ''}';

  @override
  void initState() {
    super.initState();
    final e = widget.editingEntry;
    _entryDate = DateUtils2.dayOnly(e?.entryDate ?? widget.initialDate);
    _titleController = TextEditingController(text: e?.title ?? '');
    _contentController = TextEditingController(text: e?.content ?? '');
    _selectedTags.addAll(e?.tags ?? []);
    _imagePaths.addAll(e?.imagePaths ?? []);
    _titleController.addListener(_scheduleDraftSave);
    _contentController.addListener(_scheduleDraftSave);
    _restoreDraft();
    _loadCurrentMood();
  }

  Future<void> _loadCurrentMood() async {
    final repo = ref.read(moodRepositoryProvider);
    final mood = await repo.getMoodByDate(_entryDate);
    if (mounted && mood != null) {
      setState(() => _selectedMoodId = mood.moodTypeId);
    }
  }

  Future<void> _restoreDraft() async {
    if (_isEditing) return;
    final repo = ref.read(settingsRepositoryProvider);
    final raw = await repo.get(_draftKey);
    if (raw == null || !mounted) return;
    // 异步读库期间用户可能已经开始打字：只有两处都还空着才恢复草稿，
    // 否则会把刚打的字覆盖掉。
    if (_titleController.text.isNotEmpty ||
        _contentController.text.isNotEmpty) {
      return;
    }
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      _titleController.text = data['title'] as String? ?? '';
      _contentController.text = data['content'] as String? ?? '';
    } catch (_) {
      // 草稿损坏时忽略，不阻塞编辑。
    }
  }

  void _scheduleDraftSave() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(seconds: 2), _saveDraft);
  }

  Future<void> _saveDraft() async {
    if (_isEditing) return;
    final repo = ref.read(settingsRepositoryProvider);
    await repo.set(
      _draftKey,
      jsonEncode({
        'title': _titleController.text,
        'content': _contentController.text,
      }),
    );
  }

  Future<void> _clearDraft() async {
    final repo = ref.read(settingsRepositoryProvider);
    await repo.delete(_draftKey);
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _glass.dispose();
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final picker = ImagePicker();
    final files = await picker.pickMultiImage();
    if (files.isEmpty) return;
    final dir = await getApplicationDocumentsDirectory();
    final imageDir = Directory('${dir.path}/diary_images');
    if (!await imageDir.exists()) await imageDir.create(recursive: true);
    final saved = <String>[];
    for (final file in files) {
      final name = '${DateTime.now().millisecondsSinceEpoch}_${file.name}';
      final target = await File(file.path).copy('${imageDir.path}/$name');
      saved.add(target.path);
    }
    setState(() => _imagePaths.addAll(saved));
  }

  Future<void> _save() async {
    if (_saving) return;
    // 只读模式兜底：入口已守卫，但试用恰好在编辑中过期时
    // 保存也要拦（心情记录同走这里）。草稿保留，订阅后可继续。
    if (!ref.read(entitlementProvider).canWrite) {
      await guardWrite(context);
      return;
    }
    final s = AppStrings.of(context);
    // 先停掉草稿定时器：否则它可能在保存过程中再次把刚清掉的草稿写回来，
    // 下次新建日记时会把上一篇的内容恢复出来。
    _draftTimer?.cancel();
    setState(() => _saving = true);
    try {
      final repo = ref.read(diaryRepositoryProvider);
      final title = _titleController.text.trim();
      final content = _contentController.text.trim();
      if (content.isEmpty && title.isEmpty && _imagePaths.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.writeSomethingFirst)),
          );
        }
        return;
      }
      if (_isEditing) {
        final e = widget.editingEntry!;
        await repo.updateEntry(e.copyWith(
          title: title,
          content: content,
          entryDate: _entryDate,
          tags: _selectedTags.toList(),
          imagePaths: _imagePaths,
        ));
      } else {
        await repo.createEntry(
          title: title,
          content: content,
          entryDate: _entryDate,
          tags: _selectedTags.toList(),
          imagePaths: _imagePaths,
        );
        await _clearDraft();
      }
      // 心情：只有用户主动选了心情才写入；已有心情不会被新增日记自动覆盖。
      if (_selectedMoodId != null) {
        final moodRepo = ref.read(moodRepositoryProvider);
        await moodRepo.setMood(_entryDate, _selectedMoodId!);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      // 保存失败必须明确提示用户，不能静默失败（之前异常直接抛到按钮回调，
      // 页面停在原地、没有任何提示，看起来就是“保存没反应”）。
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.saveFailed(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (_titleController.text.isEmpty &&
        _contentController.text.isEmpty &&
        _imagePaths.isEmpty) {
      return true;
    }
    final s = AppStrings.of(context);
    final result = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.discardEditTitle),
        content: Text(s.discardEditBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(s.keepWriting),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(s.discard),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final moodTypesAsync = ref.watch(moodTypesProvider);
    final tagsAsync = ref.watch(allTagsProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard()) {
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          title: Text(_isEditing ? s.editDiary : s.writeDiary),
          flexibleSpace: NavGlassBackground(scrolled: _glass.scrolled),
          actions: [
            TextButton(
              // 文字右缘落在 20 基线上，与正文右缘对齐。
              style: TextButton.styleFrom(
                padding: const EdgeInsets.only(left: 12, right: 20),
              ),
              onPressed: _saving ? null : _save,
              child: Text(s.save),
            ),
          ],
        ),
        body: ListView(
          controller: _glass.controller,
          padding: AppTheme.pagePadding(context),
          children: [
            // 日期选择：无边框行（小日历图标 + 日期 + 星期 + 箭头），
            // 下面一条细分隔线，不再用卡片盒子。
            InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _entryDate,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                );
                if (picked != null) {
                  setState(() => _entryDate = DateUtils2.dayOnly(picked));
                  await _loadCurrentMood();
                }
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      s.formatFull(_entryDate),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      s.weekdayName(_entryDate),
                      style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 24),
            const SizedBox(height: 16),
            // 心情选择
            Text(s.todayMood, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            moodTypesAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(s.moodLoadFailed(e)),
              data: (types) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: types.map((type) {
                  final def = Moods.byId(type.id);
                  final color = def?.color ?? Color(type.colorValue);
                  final selected = _selectedMoodId == type.id;
                  // 选中时轻微放大（1.06），给点选反馈。
                  return AnimatedScale(
                    scale: selected ? 1.06 : 1.0,
                    duration: const Duration(milliseconds: 150),
                    curve: Curves.easeOut,
                    child: ChoiceChip(
                      label: Text(def != null ? s.moodName(def.id) : type.name),
                      selected: selected,
                      selectedColor: color.withOpacity(0.25),
                      onSelected: (_) {
                        setState(() => _selectedMoodId = type.id);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            // 标题 + 正文：无边框写作区（Day One 式干净排版）。
            // 标题加大加粗，正文行高放宽；只有一条细分隔线，
            // 不再用卡片盒子把两块输入框框起来。
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                hintText: s.titleHint,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              style: const TextStyle(
                  fontSize: 26, fontWeight: FontWeight.w700, height: 1.3),
            ),
            const Divider(height: 24),
            TextField(
              controller: _contentController,
              decoration: InputDecoration(
                hintText: s.bodyHint,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              style: const TextStyle(fontSize: 17, height: 1.8),
              maxLines: null,
              minLines: 12,
            ),
            const SizedBox(height: 16),
            // 标签
            Text(s.tags, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            tagsAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(s.tagLoadFailed(e)),
              data: (tags) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ...tags.map((tag) {
                    final selected = _selectedTags.contains(tag.name);
                    return FilterChip(
                      label: Text(tag.name),
                      selected: selected,
                      onSelected: (value) {
                        setState(() {
                          if (value) {
                            _selectedTags.add(tag.name);
                          } else {
                            _selectedTags.remove(tag.name);
                          }
                        });
                      },
                    );
                  }),
                  ActionChip(
                    label: Text(s.customTag),
                    onPressed: () async {
                      final name = await _askTagName();
                      if (name != null && name.trim().isNotEmpty) {
                        final tagRepo = ref.read(tagRepositoryProvider);
                        await tagRepo.getOrCreateTag(name.trim());
                        setState(() => _selectedTags.add(name.trim()));
                        ref.invalidate(allTagsProvider);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // 图片
            Row(
              children: [
                Text(s.images, style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                TextButton.icon(
                  // 标签文字右缘落在 20 基线上，与正文右缘对齐。
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.only(left: 8, right: 0),
                  ),
                  onPressed: _pickImages,
                  icon: const Icon(Icons.add_photo_alternate_outlined,
                      size: AppTheme.iconGlyphSize),
                  label: Text(s.pickFromAlbum),
                ),
              ],
            ),
            if (_imagePaths.isNotEmpty)
              SizedBox(
                height: 96,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _imagePaths.length,
                  itemBuilder: (context, index) {
                    final path = _imagePaths[index];
                    return Stack(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.file(
                              File(path),
                              width: 96,
                              height: 96,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        Positioned(
                          right: 8,
                          top: 0,
                          child: GestureDetector(
                            onTap: () =>
                                setState(() => _imagePaths.removeAt(index)),
                            child: const CircleAvatar(
                              radius: 11,
                              child: Icon(Icons.close, size: 14),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<String?> _askTagName() async {
    final s = AppStrings.of(context);
    final controller = TextEditingController();
    return showAppDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.newTag),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: s.tagName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
  }
}
