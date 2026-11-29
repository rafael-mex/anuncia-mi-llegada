import 'dart:async';
import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/data/models/history_items.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/layouts/history_screen_layout.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:anuncia_mi_llegada/utils/platform_dialog_helper.dart';
import 'package:anuncia_mi_llegada/utils/resend_message_helper.dart';
import 'package:anuncia_mi_llegada/utils/send_message_helper.dart';
import 'package:anuncia_mi_llegada/utils/sos_message_helper.dart';
import 'package:flutter/material.dart';

/// Categorías disponibles en el filtro del historial.
///
/// Deben coincidir con los valores que produce `transportCategory`; si no,
/// los mensajes de ese transporte nunca aparecen al filtrar.
const List<String> historyCategories = [
  'TODOS',
  'LÍNEAS',
  'CABLEBÚS',
  'CORREDORES',
  'METRO',
  'METROBÚS',
  'MEXÍBUS',
  'MEXICABLE',
  'PUMABÚS',
  'RTP',
  'TREN LIGERO',
  'TRENES V.M',
  'TROLEBÚS',
  'SOS',
  'UBI.PERSONALIZADA',
];

class HistoryScreen extends StatefulWidget {
  static const name = 'history_screen';

  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String selectCategory = 'TODOS';

  Widget _buildMessageTitle(HistoryItems history) {
    if (history.category == 'SOS' &&
        history.stationName.startsWith(sosMessagePrefix)) {
      return Text(
        sosMessagePrefix,
        style: AppTheme.nunitoFamily.copyWith(color: AppTheme.sosRed),
      );
    }

    final text =
        history.stationName[0].toUpperCase() + history.stationName.substring(1);
    return Text(text, style: AppTheme.nunitoFamily);
  }

  Future<void> _resendMessage(HistoryItems record) async {
    final result = await resendHistoryMessage(record);

    if (result == SendMessageResult.whatsappUnavailable ||
        result == SendMessageResult.failed) {
      if (mounted) {
        await SendMessageHelper.showSendMessageError(context, result);
      }
    }
  }

  Future<bool> _confirmDelete(BuildContext context, HistoryItems item) async {
    final completer = Completer<bool>();
    showPlatformDialog(
      context: context,
      title: '¿Eliminar este elemento?',
      content: 'Se eliminará "${item.stationName}" del historial.',
      barrierDismissible: false,
      actions: [
        PlatformDialogAction(
          text: 'Rechazar',
          isCancel: true,
          onPressed: () => completer.complete(false),
        ),
        PlatformDialogAction(
          text: 'Continuar',
          isDestructive: true,
          onPressed: () => completer.complete(true),
        ),
      ],
    );
    //Respaldo por si el diálogo se cierra tocando el fondo.
    return completer.future.timeout(
      const Duration(seconds: 60),
      onTimeout: () => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      //Implementación del backgroundColor
      backgroundColor: Colors.transparent,
      body: ValueListenableBuilder<ThemeMode>(
        valueListenable: isTrueDarkMode,
        builder: (context, themeMode, _) {
          final isDark =
              themeMode == ThemeMode.dark ||
              (themeMode == ThemeMode.system &&
                  MediaQuery.platformBrightnessOf(context) == Brightness.dark);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            decoration: BoxDecoration(
              color: isDark ? null : AppTheme.backgroundColorLM,
              gradient: isDark ? AppTheme.backgroundColorDM : null,
            ),
            //-------------------------------------
            child: HistoryScreenLayout(
              historyWidget: Column(
                children: [
                  ValueListenableBuilder<List<HistoryItems>>(
                    valueListenable: PreferencesService.historyList,
                    builder: (context, historyItems, _) {
                      final currentLabel = selectCategory == 'TODOS'
                          ? 'TODOS (${historyItems.length})'
                          : selectCategory;

                      return SizedBox(
                        height: 30,
                        child: Align(
                          alignment: Alignment.center,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: AdaptivePopupMenuButton.widget<String>(
                              items: [
                                for (final category in historyCategories)
                                  AdaptivePopupMenuItem<String>(
                                    label: category == 'TODOS'
                                        ? 'TODOS (${historyItems.length})'
                                        : category,
                                    value: category,
                                    selected: category == selectCategory,
                                  ),
                              ],
                              onSelected: (_, item) {
                                final value = item.value;
                                if (value == null) return;
                                setState(() => selectCategory = value);
                              },
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    currentLabel,
                                    style: AppTheme.metroStyle,
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 18,
                                    color: AppTheme.metroStyle.color,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Divider(
                    color: Color(0xFFF69346),
                    thickness: 1,
                    height: 8,
                    indent: 20,
                    endIndent: 20,
                  ),
                  const SizedBox(height: 10),
                  //Historial
                  Expanded(
                    child: ValueListenableBuilder<List<HistoryItems>>(
                      valueListenable: PreferencesService.historyList,
                      builder: (context, historyItems, _) {
                        final filteredList = selectCategory == 'TODOS'
                            ? historyItems
                            : historyItems
                                  .where(
                                    (item) => item.category == selectCategory,
                                  )
                                  .toList();

                        if (filteredList.isEmpty) {
                          return const Center(
                            child: Text(
                              'Aún no has anunciado tu llegada',
                              style: AppTheme.nunitoFamilySubtitle,
                            ),
                          );
                        }

                        return ListView.builder(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          itemCount: filteredList.length,
                          itemBuilder: (context, index) {
                            final history = filteredList[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: Dismissible(
                                key: ValueKey(history.id),
                                direction: DismissDirection.endToStart,
                                background: Container(
                                  alignment: Alignment.centerRight,
                                  padding: const EdgeInsets.only(right: 24),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD32F2F),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.white,
                                  ),
                                ),
                                confirmDismiss: (_) =>
                                    _confirmDelete(context, history),
                                onDismissed: (_) =>
                                    PreferencesService.deleteHistoryItem(
                                      history.id,
                                    ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => _resendMessage(history),
                                    onLongPress: () async {
                                      final confirm = await _confirmDelete(
                                        context,
                                        history,
                                      );
                                      if (confirm) {
                                        await PreferencesService.deleteHistoryItem(
                                          history.id,
                                        );
                                      }
                                    },
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 12.0,
                                          ),
                                          child: const Icon(
                                            Icons.chat_bubble_outline_rounded,
                                            color: Color(0xFFF69346),
                                            size: 26,
                                          ),
                                        ),
                                        const SizedBox(width: 15),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              _buildMessageTitle(history),
                                              const SizedBox(height: 2),
                                              Text(
                                                history.transportAndLineName,
                                                style: AppTheme
                                                    .nunitoFamilySubtitle,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
