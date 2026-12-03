import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import '../state.dart';
import '../theme.dart';
import '../ui.dart';

/// Confirmation UI requested by a server-side plugin. The server routes each
/// request to the browser invocation that owns it; this layer only renders it.
class PluginDialogLayer extends StatelessWidget {
  const PluginDialogLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final prompt = app.pluginDialog;
    if (prompt == null) return const SizedBox.shrink();
    void close(bool confirmed) => app.completePluginDialog(prompt, confirmed);
    final l = context.l10n;
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              close(false);
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => close(false),
                  child: ColoredBox(color: ba(0.65)),
                ),
              ),
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = (constraints.maxWidth - 32)
                        .clamp(220.0, 460.0)
                        .toDouble();
                    return SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 24,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight - 48)
                              .clamp(0.0, constraints.maxHeight)
                              .toDouble(),
                        ),
                        child: Center(
                          child: Container(
                            width: width,
                            padding: const EdgeInsets.all(28),
                            decoration: squircle(
                              24,
                              color: P.dark
                                  ? const Color(0xFF1C1C1F)
                                  : P.floating,
                              side: BorderSide(
                                color: P.dark ? wa(0.08) : ba(0.08),
                              ),
                              shadows: [
                                BoxShadow(
                                  color: ba(P.dark ? 0.6 : 0.2),
                                  blurRadius: 48,
                                  offset: const Offset(0, 20),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                tx(prompt.name, 12, w: w600, c: P.faint),
                                const SizedBox(height: 8),
                                tx(prompt.title, 20, w: w700, f: F.semi),
                                if (prompt.message.isNotEmpty) ...[
                                  const SizedBox(height: 14),
                                  tx(
                                    prompt.message,
                                    14,
                                    w: w500,
                                    c: P.muted,
                                    h: 1.5,
                                  ),
                                ],
                                const SizedBox(height: 24),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Btn(
                                      label: prompt.cancelText.isEmpty
                                          ? l.actionCancel
                                          : prompt.cancelText,
                                      kind: BtnKind.secondary,
                                      onTap: () => close(false),
                                    ),
                                    const SizedBox(width: 8),
                                    Btn(
                                      label: prompt.confirmText.isEmpty
                                          ? l.actionConfirm
                                          : prompt.confirmText,
                                      kind: prompt.danger
                                          ? BtnKind.danger
                                          : BtnKind.primary,
                                      onTap: () => close(true),
                                    ),
                                  ],
                                ),
                              ],
                            ),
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
      ),
    );
  }
}
