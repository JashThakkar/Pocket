import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/adder.dart';
import '../data/links.dart';
import 'scope.dart';
import 'sheets.dart';
import 'widgets.dart';

class AddPage extends StatefulWidget {
  const AddPage({super.key});

  @override
  State<AddPage> createState() => _AddPageState();
}

class _AddPageState extends State<AddPage> {
  final link = TextEditingController();
  String? problem;
  bool importing = false;

  @override
  void dispose() {
    link.dispose();
    super.dispose();
  }

  Future<void> add() async {
    if (link.text.trim().isEmpty) {
      link.text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
      if (!mounted) return;
      if (link.text.isEmpty) {
        setState(() => problem = 'Nothing copied yet. Copy a link in YouTube, then come back.');
        return;
      }
    }
    final result = await addLinks(context, link.text);
    if (!mounted) return;
    setState(() => problem = result.problem);
    if (result.added) {
      link.clear();
      FocusScope.of(context).unfocus();
    }
  }

  Future<void> import() async {
    final adder = Pocket.of(context).adder;
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isEmpty || !mounted) return;
    setState(() => importing = true);
    var failed = 0;
    for (final f in files) {
      try {
        await adder.importFile(f.name, (target) => f.readAsByteStream().cast<List<int>>().pipe(target.openWrite()));
      } catch (e) {
        debugPrint('Import failed: $e');
        failed++;
      }
    }
    if (!mounted) return;
    setState(() => importing = false);
    final saved = files.length - failed;
    say(context, failed == 0 ? 'Added ${files.length == 1 ? '1 file' : '$saved files'}' : 'Added $saved, couldn’t read $failed');
  }

  @override
  Widget build(BuildContext context) {
    final Pocket(:adder, :library) = Pocket.of(context);
    final t = Theme.of(context);
    final links = youtubeIds(link.text).length;
    return ListenableBuilder(
      listenable: Listenable.merge([adder, library]),
      builder: (context, _) => ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(20, MediaQuery.viewPaddingOf(context).top + 28, 20, bottomSpace(context)),
        children: [
          Text('Add songs', style: t.textTheme.displaySmall!.copyWith(fontSize: 32)),
          const SizedBox(height: 20),
          TextField(
            controller: link,
            style: t.textTheme.bodyLarge,
            keyboardType: TextInputType.url,
            minLines: 1,
            maxLines: 4,
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => add(),
            onChanged: (_) => setState(() => problem = null),
            decoration: InputDecoration(
              hintText: 'YouTube link, or several',
              errorText: problem,
              errorMaxLines: 3,
              suffixIcon: link.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear link',
                      onPressed: () => setState(() {
                        link.clear();
                        problem = null;
                      }),
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: add, child: Text(link.text.trim().isEmpty ? 'Paste and add' : (links > 1 ? 'Add $links songs' : 'Add song'))),
          const SizedBox(height: 28),
          if (adder.jobs.length > 1) _Progress(adder),
          for (final job in _inOrder(adder.jobs)) _JobRow(job: job, adder: adder),
          if (adder.jobs.isEmpty)
            Text('You can also press Share on a video in YouTube and choose Pocket.', style: t.textTheme.bodyMedium),
          const SizedBox(height: 28),
          _Setting(
            icon: Icons.folder_open_rounded,
            title: importing ? 'Adding files' : 'Add files from this phone',
            onTap: importing ? null : import,
          ),
          _Setting(
            icon: Icons.graphic_eq_rounded,
            title: 'Save as ${adder.format.toUpperCase()}',
            detail: adder.format == 'm4a' ? 'Best quality, quickest to save' : 'Works on older devices, slower to save',
            trailing: Text(adder.format == 'm4a' ? 'Use MP3' : 'Use M4A',
                style: t.textTheme.labelLarge!.copyWith(fontSize: 15, color: t.colorScheme.primary)),
            onTap: () => library.set('format', adder.format == 'm4a' ? 'mp3' : 'm4a'),
          ),
          _Setting(
            icon: Icons.sync_rounded,
            title: adder.updating ? 'Updating downloader' : 'Update downloader',
            detail: 'Happens by itself. Try it if links stop working.',
            onTap: adder.updating
                ? null
                : () async {
                    final worked = await adder.updateDownloader();
                    if (context.mounted) say(context, worked ? 'Downloader is up to date' : 'Couldn’t update. Check your internet.');
                  },
          ),
        ],
      ),
    );
  }
}

/// What is being added first, then what needs attention, then what is done.
List<AddJob> _inOrder(List<AddJob> jobs) => [
      ...jobs.where((j) => j.active),
      ...jobs.where((j) => j.state == JobState.failed),
      ...jobs.reversed.where((j) => j.state == JobState.done),
    ];

class _Progress extends StatelessWidget {
  const _Progress(this.adder);
  final Adder adder;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final jobs = adder.jobs;
    final done = jobs.where((j) => j.state == JobState.done).length;
    final failed = jobs.where((j) => j.state == JobState.failed).toList();
    final working = jobs.any((j) => j.active);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$done of ${jobs.length} saved', style: t.textTheme.titleLarge),
            if (working) Text('Keep Pocket open until they’re all in.', style: t.textTheme.bodyMedium),
          ]),
        ),
        if (!working && failed.length > 1)
          TextButton(onPressed: () => adder.retry(failed), child: Text('Retry ${failed.length}')),
      ]),
    );
  }
}

class _Setting extends StatelessWidget {
  const _Setting({required this.icon, required this.title, this.detail, this.trailing, this.onTap});
  final IconData icon;
  final String title;
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Icon(icon, color: t.colorScheme.onSurfaceVariant),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: t.textTheme.titleMedium),
                if (detail != null) Text(detail!, style: t.textTheme.bodySmall),
              ]),
            ),
            if (trailing != null) Padding(padding: const EdgeInsets.only(left: 12), child: trailing),
          ]),
        ),
      ),
    );
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow({required this.job, required this.adder});
  final AddJob job;
  final Adder adder;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final failed = job.state == JobState.failed;
    final status = switch (job.state) {
      JobState.waiting => 'Waiting',
      JobState.preparing => adder.updating ? 'Updating downloader' : 'Finding the song',
      JobState.downloading => job.percent >= 100 ? 'Converting' : 'Downloading ${job.percent.round()}%',
      JobState.saving => 'Saving',
      JobState.done => 'Saved to ${Pocket.of(context).library.playlist(job.playlistId ?? '')?.name ?? 'Songs'}',
      JobState.failed => job.problem ?? 'Couldn’t save this link.',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(job.title ?? (failed ? 'Couldn’t add song' : 'New song'),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.titleMedium),
            Text(status, style: t.textTheme.bodyMedium!.copyWith(color: failed ? t.colorScheme.error : null)),
            if (job.active)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: CustomPaint(
                  size: const Size(double.infinity, 2),
                  painter: _Thread(job.percent / 100, t.colorScheme.outlineVariant, t.colorScheme.secondary),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 8),
        if (failed)
          IconButton(tooltip: 'Try again', onPressed: () => adder.retry([job]), icon: const Icon(Icons.refresh_rounded)),
        if (job.state == JobState.done)
          Padding(padding: const EdgeInsets.all(12), child: Icon(Icons.check_rounded, color: t.colorScheme.primary))
        else
          IconButton(
            tooltip: job.active ? 'Cancel' : 'Remove from list',
            onPressed: () => adder.remove(job),
            icon: const Icon(Icons.close_rounded),
          ),
      ]),
    );
  }
}

class _Thread extends CustomPainter {
  _Thread(this.done, this.base, this.lit);
  final double done;
  final Color base;
  final Color lit;

  @override
  void paint(Canvas canvas, Size size) =>
      paintStitches(canvas, Path()..moveTo(1, 1)..lineTo(size.width - 1, 1), base: base, lit: lit, done: done);

  @override
  bool shouldRepaint(_Thread old) => old.done != done || old.base != base || old.lit != lit;
}
