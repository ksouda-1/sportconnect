import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../theme.dart';
import 'app_shell.dart';

void showMessage(BuildContext context, String text) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  // Floating snack bars have a fixed width, which must fit on phones
  final width = MediaQuery.sizeOf(context).width;
  messenger.showSnackBar(SnackBar(content: Text(text), width: width < 460 ? width - 32 : 420));
}

/// Keeps content centered and not too wide, with space at the sides.
class Content extends StatelessWidget {
  const Content({super.key, required this.child, this.maxWidth = 1240});
  final Widget child;
  final double maxWidth;

  /// Space at the left and right of every page.
  static double gutter(BuildContext context) => (MediaQuery.sizeOf(context).width * 0.04).clamp(16, 48);

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter(context)),
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: SizedBox(width: maxWidth, child: child),
        ),
      );
}

/// A scrolling page: the header, then centered content.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 1240});

  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const ColoredBox(color: AppColors.night, child: SiteHeader()),
          Content(
            maxWidth: maxWidth,
            child: Padding(
              padding: const EdgeInsets.only(top: 32, bottom: 56),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ]),
      );
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            Semantics(header: true, child: Text(text, style: display(isPhone(context) ? 44 : 60))),
            ?trailing,
          ],
        ),
      );
}

/// A dark box with a title.
class Section extends StatelessWidget {
  const Section({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (title != null) ...[
                Semantics(header: true, child: Text(title!, style: Theme.of(context).textTheme.titleLarge)),
                const SizedBox(height: 12),
              ],
              ...children,
            ]),
          ),
        ),
      );
}

/// A message in place of a list: nothing here, or something went wrong.
class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.sports_soccer, this.action});
  final String text;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 40, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}

/// Loads data and shows a spinner, an error with a retry button, or the result.
/// Loads again when [loadKey] changes (for example new filters) or when [reloadOn] fires.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.load, required this.builder, this.around, this.loadKey, this.reloadOn});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;

  /// Put around the spinner or the error, for views that are a whole page.
  final Widget Function(Widget child)? around;
  final Object? loadKey;
  final Listenable? reloadOn;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  T? _data;
  Object? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    widget.reloadOn?.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(AsyncView<T> old) {
    super.didUpdateWidget(old);
    if (old.reloadOn != widget.reloadOn) {
      old.reloadOn?.removeListener(_load);
      widget.reloadOn?.addListener(_load);
    }
    if (old.loadKey != widget.loadKey) {
      _data = null;
      _load();
    }
  }

  @override
  void dispose() {
    widget.reloadOn?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _error = null);
    T? data;
    Object? error;
    try {
      data = await widget.load();
    } catch (e) {
      error = e;
    }
    // Ignore answers that arrive after a newer request or after the page closed
    if (!mounted || request != _request) return;
    setState(() {
      _error = error;
      if (error == null) _data = data;
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (_error == null && data != null) return widget.builder(context, data);
    final child = _error == null
        ? const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
        : EmptyState(
            context.errorText(_error!),
            icon: Icons.error_outline,
            action: OutlinedButton(onPressed: _load, child: Text(context.t('retry'))),
          );
    return widget.around?.call(child) ?? child;
  }
}

enum ButtonKind { filled, outlined, danger }

/// A button that shows progress while its action runs, blocks double clicks and reports API errors.
class ActionButton extends StatefulWidget {
  const ActionButton({super.key, required this.label, required this.onPressed, this.kind = ButtonKind.filled, this.confirm, this.onError});

  final String label;
  final Future<void> Function()? onPressed;
  final ButtonKind kind;

  /// Asked first; the action only runs when this gives true.
  final Future<bool> Function()? confirm;

  /// Handle the error yourself, for example next to a form. Otherwise it appears at the bottom of the screen.
  final void Function(Object error)? onError;

  @override
  State<ActionButton> createState() => ActionButtonState();
}

class ActionButtonState extends State<ActionButton> {
  bool _busy = false;

  /// Also called through a GlobalKey, to press the button with the Enter key.
  Future<void> press() async {
    if (_busy || widget.onPressed == null) return;
    if (widget.confirm != null && !await widget.confirm!()) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } catch (e) {
      if (mounted) widget.onError != null ? widget.onError!(e) : showMessage(context, context.errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = _busy || widget.onPressed == null ? null : press;
    final child = _busy
        ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: widget.label))
        : Text(widget.label);
    final error = Theme.of(context).colorScheme.error;
    return switch (widget.kind) {
      ButtonKind.filled => FilledButton(onPressed: onPressed, child: child),
      ButtonKind.outlined => OutlinedButton(onPressed: onPressed, child: child),
      ButtonKind.danger => OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(foregroundColor: error, side: BorderSide(color: error, width: 2)),
          child: child,
        ),
    };
  }
}

/// A red message inside a form.
class FormErrorText extends StatelessWidget {
  const FormErrorText(this.text, {super.key});
  final String? text;

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(text!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        );
}

/// Ask before doing something that can't be undone. Returns true when confirmed.
Future<bool> confirm(BuildContext context, {required String title, required String text, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Text(text)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('cancel_action'))),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// A dropdown whose first entry ([anyLabel]) means "no choice" (null).
class ChoiceField extends StatelessWidget {
  const ChoiceField({
    super.key,
    required this.label,
    required this.anyLabel,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String anyLabel;
  final String? value;

  /// value → text
  final Map<String, String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => InputDecorator(
        decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            value: options.containsKey(value) ? value : null,
            dropdownColor: AppColors.turfLight,
            isExpanded: true,
            items: [
              DropdownMenuItem(value: null, child: Text(anyLabel, overflow: TextOverflow.ellipsis)),
              for (final e in options.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: onChanged,
          ),
        ),
      );
}

/// A choice out of a few. The chosen one is white.
class PickChip extends StatelessWidget {
  const PickChip(this.label, {super.key, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppColors.ink : AppColors.turfLight,
          borderRadius: BorderRadius.circular(6),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: _ChipText(label, selected: selected)),
        ),
      );
}

/// A chip that opens a list. The first entry ([anyLabel]) means "no choice" (null).
class MenuChip extends StatelessWidget {
  const MenuChip({
    super.key,
    required this.label,
    required this.anyLabel,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  /// What is being chosen, for the tooltip and screen readers.
  final String label;
  final String anyLabel;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => Material(
        color: value != null ? AppColors.ink : AppColors.turfLight,
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        child: PopupMenuButton<String>(
          tooltip: label,
          position: PopupMenuPosition.under,
          initialValue: value ?? '',
          onSelected: (v) => onChanged(v.isEmpty ? null : v),
          itemBuilder: (_) => [
            PopupMenuItem(value: '', child: Text(anyLabel)),
            for (final o in options) PopupMenuItem(value: o, child: Text(o)),
          ],
          child: _ChipText(value ?? anyLabel, selected: value != null, icon: Icons.expand_more),
        ),
      );
}

class _ChipText extends StatelessWidget {
  const _ChipText(this.text, {required this.selected, this.icon});
  final String text;
  final bool selected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.night : AppColors.ink;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: EdgeInsets.only(left: 16, right: icon == null ? 16 : 10),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(text, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
        if (icon != null) ...[const SizedBox(width: 4), Icon(icon, size: 22, color: color)],
      ]),
    );
  }
}

/// A small label with one or more lines under it.
class Fact extends StatelessWidget {
  const Fact(this.label, this.lines, {super.key});
  final String label;
  final List<Widget> lines;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 15, color: AppColors.inkSoft)),
          ...lines,
        ]),
      );
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = AppTagColor.neutral, this.icon});
  final String text;
  final AppTagColor color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.background, borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 16, color: color.text), const SizedBox(width: 4)],
          Flexible(
            child: Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: color.text)),
          ),
        ]),
      );
}

enum AppTagColor {
  neutral(AppColors.line, AppColors.ink),
  danger(Color(0xFF5A1B12), Color(0xFFFFD9D2)),
  action(AppColors.bib, AppColors.onBib);

  const AppTagColor(this.background, this.text);
  final Color background;
  final Color text;
}
