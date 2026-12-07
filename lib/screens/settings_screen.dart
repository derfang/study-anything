import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/study_models.dart';
import '../services/course_repository_service.dart';
import '../services/progress_service.dart';
import '../services/settings_service.dart';
import '../widgets/worddown_scaffold.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsService _settings = SettingsService();
  final CourseRepositoryService _repo = CourseRepositoryService();
  final ProgressService _progress = ProgressService();

  @override
  Widget build(BuildContext context) {
    return WordDownScaffold(
      title: 'Settings & Data',
      maxWidth: WordDownScaffold.responsiveMaxWidth(desktop: 820, mobile: 640),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const _SectionHeader('Active Question Types'),
          Container(
            decoration: WordDownScaffold.glassCardDecoration(),
            child: Column(
              children: [
                for (final type in QuestionType.values)
                  SwitchListTile(
                    title: Text(type.displayLabel),
                    value: _settings.isQuestionTypeEnabled(type),
                    onChanged: (val) async {
                      await _settings.setQuestionTypeEnabled(type, val);
                      setState(() {});
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SectionHeader('Spaced Repetition & Audio'),
          Container(
            decoration: WordDownScaffold.glassCardDecoration(),
            child: Column(
              children: [
                ListTile(
                  title: const Text('Review Mistake Penalty'),
                  subtitle: Text(
                    _settings.reviewMistakePenalty == 'oneStep'
                        ? 'Demote by 1 step'
                        : 'Reset to Step 1 (1 day)',
                    style: const TextStyle(color: Colors.white60),
                  ),
                  trailing: DropdownButton<String>(
                    value: _settings.reviewMistakePenalty,
                    dropdownColor: const Color(0xFF1E293B),
                    items: const [
                      DropdownMenuItem(
                        value: 'step1',
                        child: Text('Reset to Step 1'),
                      ),
                      DropdownMenuItem(
                        value: 'oneStep',
                        child: Text('Demote 1 Step'),
                      ),
                    ],
                    onChanged: (val) async {
                      if (val != null) {
                        await _settings.setReviewMistakePenalty(val);
                        setState(() {});
                      }
                    },
                  ),
                ),
                SwitchListTile(
                  title: const Text('Auto-queue imported questions'),
                  subtitle: const Text(
                    'Automatically add newly imported AI questions to To Learn',
                    style: TextStyle(color: Colors.white60),
                  ),
                  value: _settings.autoQueueImportedQuestions,
                  onChanged: (val) async {
                    await _settings.setAutoQueueImportedQuestions(val);
                    setState(() {});
                  },
                ),
                SwitchListTile(
                  title: const Text('Sound Effects'),
                  value: _settings.enableSoundEffects,
                  onChanged: (val) async {
                    await _settings.setSoundEffects(val);
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SectionHeader('Courses & Backup'),
          Container(
            decoration: WordDownScaffold.glassCardDecoration(),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.sync, color: Colors.cyanAccent),
                  title: const Text('Reload Bundled Repo Courses'),
                  subtitle: const Text(
                    'Merges new lessons from assets/courses/ without overwriting your edits',
                    style: TextStyle(color: Colors.white60),
                  ),
                  onTap: () async {
                    final added = await _repo.reloadBundledCourses(
                      queueNewQuestions: _settings.autoQueueImportedQuestions,
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content:
                            Text('Bundled sync complete ($added new questions).'),
                      ),
                    );
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                ListTile(
                  leading: const Icon(Icons.download, color: Colors.indigoAccent),
                  title: const Text('Copy Full JSON Backup'),
                  onTap: () async {
                    final jsonStr = _repo.exportAllBackupJson();
                    await Clipboard.setData(ClipboardData(text: jsonStr));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Full courses backup copied to clipboard.'),
                      ),
                    );
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                ListTile(
                  leading:
                      const Icon(Icons.upload_file, color: Colors.indigoAccent),
                  title: const Text('Import Course / Lesson / Backup JSON File'),
                  onTap: () async {
                    final res = await FilePicker.platform.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: ['json'],
                    );
                    if (res == null || res.files.single.path == null) return;
                    try {
                      final content =
                          await File(res.files.single.path!).readAsString();
                      final imported = await _repo.importJson(content);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(imported.summary)),
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Import failed: $e')),
                      );
                    }
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_forever,
                      color: Colors.redAccent),
                  title: const Text(
                    'Reset All SRS Progress',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: const Color(0xFF1E293B),
                        title: const Text('Reset All Progress?'),
                        content: const Text(
                          'This clears all review steps, mastered states, and To Learn queues. Your courses/questions remain intact.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text(
                              'Reset',
                              style: TextStyle(color: Colors.redAccent),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await _progress.resetAllProgress();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Progress reset.')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: Colors.indigoAccent,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}
