import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../services/jamaat_service.dart';
import '../services/location_config_service.dart';
import '../services/prayer_time_engine.dart';
import '../services/prayer_aux_calculator.dart';
import '../models/location_config.dart';
import '../core/constants.dart';
import '../core/locale_text.dart';
import '../utils/jamaat_csv_parser.dart';
import '../utils/jamaat_time_input_formatter.dart';
import 'package:intl/intl.dart';
import 'package:adhan_dart/adhan_dart.dart';

List<String> adminBulkInstructionLines(Locale locale) {
  final isEnglish = locale.languageCode == 'en';
  if (isEnglish) {
    return const [
      '• Import CSV: Upload CSV file with jamaat times',
      '• CSV Format: Date, Fajr, Dhuhr, Asr, Sunset/Maghrib, Isha',
      '• Date formats: 15-Jan, 15-01 or 15/01 (day first)',
      '• No year needed: one file is used every year',
      '• Empty cells are automatically skipped',
      '• Sunset times are converted to Maghrib (+3 minutes)',
      '• Export CSV: Download current data as CSV',
    ];
  }

  return const [
    '• Import CSV: জামাতের সময়সহ CSV ফাইল আপলোড করুন',
    '• CSV Format: Date, Fajr, Dhuhr, Asr, Sunset/Maghrib, Isha',
    '• Date formats: 15-Jan, 15-01 বা 15/01 (আগে দিন)',
    '• বছর লাগবে না: একটি ফাইলই প্রতি বছর ব্যবহার হবে',
    '• ফাঁকা সেল স্বয়ংক্রিয়ভাবে বাদ দেওয়া হয়',
    '• Sunset সময় স্বয়ংক্রিয়ভাবে Maghrib এ রূপান্তর হয় (+3 minutes)',
    '• Export CSV: বর্তমান ডেটা CSV হিসেবে ডাউনলোড করুন',
  ];
}

class AdminJamaatPanel extends StatefulWidget {
  const AdminJamaatPanel({super.key});

  @override
  State<AdminJamaatPanel> createState() => _AdminJamaatPanelState();
}

class _AdminJamaatPanelState extends State<AdminJamaatPanel>
    with SingleTickerProviderStateMixin {
  final JamaatService _jamaatService = JamaatService();
  final LocationConfigService _locationConfigService = LocationConfigService();
  TabController? _tabController;

  // Manual Entry Variables
  String _selectedCity = AppConstants.canttNames.first;
  DateTime _selectedDate = DateTime.now();
  bool _isLoading = false;
  String? _message;
  bool _isSuccess = false;

  // Jamaat time display variables (from profile screen)
  final List<String> _prayers = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
  final Map<String, TextEditingController> _jamaatControllers = {
    for (var p in ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'])
      p: TextEditingController(),
  };
  bool _adminLoading = false;
  String? _adminMsg;
  String? _editingPrayer;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadJamaatTimes();
  }

  @override
  void dispose() {
    _tabController?.dispose();
    for (final controller in _jamaatControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadJamaatTimes() async {
    setState(() {
      _adminLoading = true;
      _adminMsg = null;
    });

    try {
      final times = await _jamaatService.getJamaatTimes(
        city: _selectedCity,
        date: _selectedDate,
      );

      if (times != null) {
        // Auto-calculate Maghrib jamaat time if not present
        if (!times.containsKey('maghrib') ||
            times['maghrib'] == null ||
            times['maghrib'] == '-') {
          final calculatedMaghrib = _calculateMaghribJamaatTime();
          times['maghrib'] = calculatedMaghrib;
        }

        // Update controllers with loaded times
        for (final prayer in _prayers) {
          final key = prayer.toLowerCase();
          final controller = _jamaatControllers[prayer];
          if (controller != null) {
            final time = times[key];
            if (time != null && time.isNotEmpty && time != '-') {
              controller.text = time;
            } else {
              controller.clear();
            }
          }
        }

        setState(() {
          _adminLoading = false;
        });
      } else {
        // Maghrib is calculated, not stored, so it stays filled in.
        for (final prayer in _prayers.where((p) => p != 'Maghrib')) {
          _jamaatControllers[prayer]?.clear();
        }
        setState(() {
          _adminLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _adminLoading = false;
        _adminMsg = context.tr(
          bn: 'জামাতের সময় লোড করতে সমস্যা: $e',
          en: 'Error loading jamaat times: $e',
        );
      });
    }
  }

  Future<void> _importFromCSV() async {
    setState(() {
      _isLoading = true;
      _message = null;
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
        withData: true,
      );

      if (result != null) {
        final file = result.files.first;
        Uint8List? bytes = file.bytes;
        if (bytes == null && file.path != null && !kIsWeb) {
          bytes = await File(file.path!).readAsBytes();
        }
        if (bytes == null) {
          setState(() {
            _message = context.tr(
              bn: 'CSV ফাইল পড়া যায়নি',
              en: 'Could not read the selected CSV file',
            );
            _isSuccess = false;
          });
          return;
        }
        // Strip UTF-8 BOM if present so the header detector matches "date" etc.
        if (bytes.length >= 3 &&
            bytes[0] == 0xEF &&
            bytes[1] == 0xBB &&
            bytes[2] == 0xBF) {
          bytes = bytes.sublist(3);
        }
        final csv = parseJamaatCsv(String.fromCharCodes(bytes));
        if (csv.error != null) {
          setState(() {
            _message = switch (csv.error!) {
              JamaatCsvError.tooShort => context.tr(
                bn: 'CSV ফাইলে কমপক্ষে একটি হেডার এবং একটি ডেটা সারি থাকতে হবে',
                en: 'CSV file must have at least a header and one data row',
              ),
              JamaatCsvError.missingDateColumn => context.tr(
                bn: 'CSV ফাইলে Date কলাম থাকতে হবে',
                en: 'CSV must contain a Date column',
              ),
            };
            _isSuccess = false;
          });
          return;
        }

        final city = _selectedCity;
        var importedCount = 0;
        var saveFailures = 0;
        String? firstSaveError;
        for (final entry in csv.timesByDay.entries) {
          try {
            await _jamaatService.saveJamaatTimes(
              city: city,
              dayKey: entry.key,
              times: entry.value,
            );
            importedCount++;
          } catch (e) {
            saveFailures++;
            firstSaveError ??= '${entry.key}: $e';
            debugPrint('Error importing ${entry.key}: $e');
          }
        }
        if (!mounted) return;

        final failedCount = csv.failures.length + saveFailures;
        final firstFailure = csv.failures.isNotEmpty
            ? _describeRowFailure(csv.failures.first)
            : firstSaveError;
        final counts = [
          context.tr(
            bn: 'ইমপোর্ট সম্পন্ন: $city এর $importedCount দিন সংরক্ষিত',
            en: 'Import complete: $importedCount days saved for $city',
          ),
          if (failedCount > 0)
            context.tr(bn: '$failedCount ব্যর্থ', en: '$failedCount failed'),
          if (csv.skippedRows > 0)
            context.tr(
              bn: '${csv.skippedRows} বাদ',
              en: '${csv.skippedRows} skipped',
            ),
          if (csv.duplicateRows > 0)
            context.tr(
              bn: '${csv.duplicateRows} পুনরাবৃত্তি (শেষেরটি রাখা হয়েছে)',
              en: '${csv.duplicateRows} repeated (last one kept)',
            ),
          if (csv.missingDays > 0)
            context.tr(
              bn: 'বছরের ${csv.missingDays} দিন ফাইলে নেই',
              en: '${csv.missingDays} days of the year not in file',
            ),
        ].join(' · ');
        setState(() {
          _message = firstFailure == null
              ? counts
              : '$counts\n${context.tr(bn: 'প্রথম ত্রুটি:', en: 'First failure:')} $firstFailure';
          _isSuccess = failedCount == 0 && importedCount > 0;
        });
        if (city == _selectedCity) _loadJamaatTimes();
      }
    } catch (e) {
      setState(() {
        _message = context.tr(
          bn: 'CSV ইমপোর্ট করতে সমস্যা: $e',
          en: 'Error importing CSV: $e',
        );
        _isSuccess = false;
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _describeRowFailure(JamaatCsvRowFailure failure) {
    return switch (failure.problem) {
      JamaatCsvRowProblem.invalidDate => context.tr(
        bn: 'সারি ${failure.line}: তারিখ "${failure.value}" সঠিক নয়',
        en: 'Row ${failure.line}: invalid date "${failure.value}"',
      ),
      JamaatCsvRowProblem.invalidTime => context.tr(
        bn: 'সারি ${failure.line}: সময় "${failure.value}" সঠিক নয়',
        en: 'Row ${failure.line}: invalid time "${failure.value}"',
      ),
    };
  }

  Future<void> _exportToCSV() async {
    setState(() {
      _isLoading = true;
      _message = null;
    });

    try {
      final csvData = [
        ['Date', 'Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'],
      ];

      // 2000 is a leap year, so the loop covers all 366 possible days.
      for (
        var date = DateTime(2000);
        date.year == 2000;
        date = DateTime(date.year, date.month, date.day + 1)
      ) {
        final times = await _jamaatService.getJamaatTimes(
          city: _selectedCity,
          date: date,
        );

        if (times != null) {
          csvData.add([
            _formatDay(date),
            times['fajr'] ?? '',
            times['dhuhr'] ?? '',
            times['asr'] ?? '',
            times['maghrib'] ?? '',
            times['isha'] ?? '',
          ]);
        }
      }

      // Save file (implementation depends on platform)
      // For now, just show success message
      setState(() {
        _message =
            '${context.tr(bn: 'CSV ডেটা প্রস্তুত', en: 'CSV data prepared')} $_selectedCity. '
            '${context.tr(bn: 'মোট ডেটা:', en: 'Data:')} ${csvData.length - 1} ${context.tr(bn: 'দিন', en: 'days')}';
        _isSuccess = true;
      });
    } catch (e) {
      setState(() {
        _message = context.tr(
          bn: 'CSV এক্সপোর্ট করতে সমস্যা: $e',
          en: 'Error exporting CSV: $e',
        );
        _isSuccess = false;
      });
    } finally {
      setState(() => _isLoading = false);
    }
  }

  String _formatDay(DateTime date) => DateFormat('d-MMM', 'en').format(date);

  /// Compute Maghrib jamaat string for the selected city/date, using the
  /// same LocationConfig-driven pipeline as the home screen.
  String _calculateMaghribJamaatTime() {
    final LocationConfig config = _locationConfigService.getConfigForCity(
      _selectedCity,
    );
    final params = PrayerTimeEngine.instance.getCalculationParametersForConfig(
      config,
    );
    final prayerTimes = PrayerTimeEngine.instance.calculatePrayerTimes(
      coordinates: Coordinates(config.latitude, config.longitude),
      date: _selectedDate,
      parameters: params,
    );
    final result = PrayerAuxCalculator.instance.calculateMaghribJamaatTime(
      maghribPrayerTime: prayerTimes.maghrib,
      selectedCity: _selectedCity,
    );
    return result == '-' ? '' : result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(context.tr(bn: 'অ্যাডমিন জামাত প্যানেল', en: 'Admin Jamaat Panel')),
        centerTitle: true,
        backgroundColor: Theme.of(context).appBarTheme.backgroundColor,
        foregroundColor:
            Theme.of(context).appBarTheme.foregroundColor ?? Colors.white,
        elevation: 2,
        bottom: _tabController != null
            ? TabBar(
                controller: _tabController!,
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: [
                  Tab(
                    icon: const Icon(Icons.edit),
                    text: context.tr(bn: 'ম্যানুয়াল এন্ট্রি', en: 'Manual Data Entry'),
                  ),
                  Tab(
                    icon: const Icon(Icons.upload_file),
                    text: context.tr(bn: 'বাল্ক এন্ট্রি', en: 'Bulk Data Entry'),
                  ),
                ],
              )
            : null,
      ),
      body: _tabController != null
          ? TabBarView(
              controller: _tabController!,
              children: [
                // Manual Data Entry Tab
                _buildManualDataEntryTab(),
                // Bulk Data Entry Tab
                _buildBulkDataEntryTab(),
              ],
            )
          : const Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required Color color,
    required String title,
    required bool isCompact,
  }) {
    return Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: isCompact ? 16 : 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  DropdownButtonFormField<String> _buildCityDropdown({
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      // ignore: deprecated_member_use
      value: _selectedCity,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: context.tr(bn: 'ক্যান্টনমেন্ট', en: 'Cantt Name'),
        border: const OutlineInputBorder(),
      ),
      selectedItemBuilder: (context) {
        return AppConstants.canttNames.map((city) {
          return Align(
            alignment: Alignment.centerLeft,
            child: Text(city, maxLines: 1, overflow: TextOverflow.ellipsis),
          );
        }).toList();
      },
      items: AppConstants.canttNames.map((city) {
        return DropdownMenuItem(
          value: city,
          child: Text(city, maxLines: 1, overflow: TextOverflow.ellipsis),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildDateSelectorField() {
    return InkWell(
      onTap: () async {
        final date = await showDatePicker(
          context: context,
          initialDate: _selectedDate,
          firstDate: DateTime(_selectedDate.year),
          lastDate: DateTime(_selectedDate.year, 12, 31),
        );
        if (date != null) {
          setState(() => _selectedDate = date);
          _loadJamaatTimes();
          // Auto-calculate Maghrib when date changes
          if (_jamaatControllers['Maghrib'] != null) {
            final calculatedMaghrib = _calculateMaghribJamaatTime();
            _jamaatControllers['Maghrib']!.text = calculatedMaghrib;
          }
        }
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: context.tr(bn: 'তারিখ (প্রতি বছর)', en: 'Date (every year)'),
          border: const OutlineInputBorder(),
        ),
        child: Text(
          _formatDay(_selectedDate),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Future<void> _savePrayerTime(String prayer) async {
    final input = _jamaatControllers[prayer]?.text.trim() ?? '';
    if (input.isEmpty) {
      setState(() {
        _adminMsg = context.tr(
          bn: '$prayer এর জন্য সময় দিন',
          en: 'Please enter a time for $prayer',
        );
      });
      return;
    }

    DateTime? parsed;
    try {
      parsed = DateFormat('HH:mm').parseStrict(input);
    } catch (_) {
      try {
        parsed = DateFormat('hh:mm a').parseStrict(input);
      } catch (_) {}
    }

    if (parsed == null) {
      setState(() {
        _adminMsg = context.tr(
          bn: '$prayer এর সময় ফরম্যাট ভুল। HH:mm বা hh:mm AM/PM ব্যবহার করুন।',
          en: 'Invalid time format for $prayer. Use HH:mm or hh:mm AM/PM.',
        );
      });
      return;
    }

    final formatted = DateFormat('HH:mm').format(parsed);
    setState(() {
      _adminLoading = true;
      _adminMsg = null;
    });

    try {
      await _jamaatService.updateSingleJamaatTime(
        city: _selectedCity,
        date: _selectedDate,
        prayerName: prayer,
        time: formatted,
      );
      setState(() {
        _adminMsg = context.tr(
          bn: '$prayer এর সময় সফলভাবে সংরক্ষণ করা হয়েছে!',
          en: '$prayer time saved successfully!',
        );
        _editingPrayer = null;
      });
    } catch (e) {
      setState(() {
        _adminMsg = context.tr(
          bn: '$prayer এর সময় সংরক্ষণে সমস্যা: $e',
          en: 'Error saving $prayer time: $e',
        );
      });
    } finally {
      setState(() {
        _adminLoading = false;
      });
    }
  }

  Widget _buildPrayerRow(String prayer, {required bool isCompact}) {
    final isEditingPrayer = _editingPrayer == prayer;
    final canEdit =
        !_adminLoading && (_editingPrayer == null || isEditingPrayer);
    final canSave = !_adminLoading && isEditingPrayer;

    final labelWidth = isCompact ? 58.0 : 72.0;
    final actionSize = isCompact ? 36.0 : 40.0;
    final spacing = isCompact ? 4.0 : 8.0;

    return Padding(
      padding: EdgeInsets.only(bottom: isCompact ? 8 : 10),
      child: Row(
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(prayer, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          SizedBox(width: spacing),
          Expanded(
            child: TextField(
              controller: _jamaatControllers[prayer],
              decoration: InputDecoration(
                labelText: context.tr(bn: 'সময়', en: 'Time'),
                hintText: 'HH:mm',
                isDense: true,
              ),
              keyboardType: TextInputType.number,
              inputFormatters: const [JamaatTimeInputFormatter()],
              enabled: isEditingPrayer,
            ),
          ),
          SizedBox(width: spacing),
          Tooltip(
            message: 'Edit $prayer',
            child: SizedBox(
              width: actionSize,
              height: actionSize,
              child: ElevatedButton(
                onPressed: canEdit
                    ? () {
                        setState(() {
                          _editingPrayer = prayer;
                        });
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size(actionSize, actionSize),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Icon(Icons.edit, size: 18),
              ),
            ),
          ),
          SizedBox(width: isCompact ? 4 : 6),
          Tooltip(
            message: 'Save $prayer',
            child: SizedBox(
              width: actionSize,
              height: actionSize,
              child: ElevatedButton(
                onPressed: canSave
                    ? () async {
                        await _savePrayerTime(prayer);
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size(actionSize, actionSize),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: _adminLoading && isEditingPrayer
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_rounded, size: 18),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBulkActionButton({
    required VoidCallback? onPressed,
    required IconData icon,
    required String label,
    required Color backgroundColor,
  }) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.all(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  Widget _buildManualDataEntryTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 620;
        final isCompact = constraints.maxWidth < 430;
        final outerPadding = constraints.maxWidth < 430 ? 12.0 : 24.0;
        final cardPadding = isCompact ? 12.0 : 16.0;
        final fieldSpacing = isCompact ? 12.0 : 16.0;

        final cityDropdown = _buildCityDropdown(
          onChanged: (value) {
            if (value != null) {
              setState(() => _selectedCity = value);
              _loadJamaatTimes();
              // Auto-calculate Maghrib when city changes
              if (_jamaatControllers['Maghrib'] != null) {
                final calculatedMaghrib = _calculateMaghribJamaatTime();
                _jamaatControllers['Maghrib']!.text = calculatedMaghrib;
              }
            }
          },
        );

        final dateSelector = _buildDateSelectorField();

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.all(outerPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // City and Date Selection
                    Card(
                      child: Padding(
                        padding: EdgeInsets.all(cardPadding),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildSectionHeader(
                              icon: Icons.location_city,
                              color: Colors.blue,
                              title: context.tr(
                                bn: 'ক্যান্টনমেন্ট ও তারিখ নির্বাচন',
                                en: 'Select Cantt Name and Date',
                              ),
                              isCompact: isCompact,
                            ),
                            const SizedBox(height: 16),
                            if (isNarrow) ...[
                              cityDropdown,
                              SizedBox(height: fieldSpacing),
                              dateSelector,
                            ] else ...[
                              Row(
                                children: [
                                  Expanded(child: cityDropdown),
                                  SizedBox(width: fieldSpacing),
                                  Expanded(child: dateSelector),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Jamaat Times Display Section
                    Card(
                      child: Padding(
                        padding: EdgeInsets.all(cardPadding),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildSectionHeader(
                              icon: Icons.schedule,
                              color: Colors.green,
                              title: context.tr(bn: 'জামাতের সময়', en: 'Jamaat Times'),
                              isCompact: isCompact,
                            ),
                            const SizedBox(height: 16),
                            const Divider(height: 40),
                            Text(
                              context.tr(bn: 'জামাতের সময়:', en: 'Jamaat Times:'),
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 12),
                            for (final p in _prayers)
                              _buildPrayerRow(p, isCompact: isCompact),
                            const SizedBox(height: 12),
                            if (_adminMsg != null)
                              Text(
                                _adminMsg!,
                                style: const TextStyle(color: Colors.green),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Status Message
                    if (_message != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _isSuccess
                              ? Colors.green.shade100
                              : Colors.red.shade100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _isSuccess ? Colors.green : Colors.red,
                          ),
                        ),
                        child: Text(
                          _message!,
                          style: TextStyle(
                            color: _isSuccess
                                ? Colors.green.shade800
                                : Colors.red.shade800,
                          ),
                        ),
                      ),

                    // Loading Indicator
                    if (_isLoading)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16.0),
                          child: CircularProgressIndicator(),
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
  }

  Widget _buildBulkDataEntryTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 430;
        final outerPadding = constraints.maxWidth < 430 ? 12.0 : 24.0;
        final cardPadding = isCompact ? 12.0 : 16.0;

        final cityDropdown = _buildCityDropdown(
          onChanged: (value) {
            if (value != null) {
              setState(() => _selectedCity = value);
            }
          },
        );

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.all(outerPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Bulk Operations Section
                    Card(
                      child: Padding(
                        padding: EdgeInsets.all(cardPadding),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildSectionHeader(
                              icon: Icons.upload_file,
                              color: Colors.orange,
                              title: context.tr(bn: 'বাল্ক ডেটা এন্ট্রি', en: 'Bulk Data Entry'),
                              isCompact: isCompact,
                            ),
                            const SizedBox(height: 16),

                            cityDropdown,
                            const SizedBox(height: 16),

                            // Bulk Operation Buttons
                            LayoutBuilder(
                              builder: (context, buttonConstraints) {
                                const spacing = 8.0;
                                final maxWidth = buttonConstraints.maxWidth;
                                final buttonWidth = maxWidth < 430
                                    ? maxWidth
                                    : maxWidth < 720
                                    ? (maxWidth - spacing) / 2
                                    : (maxWidth - (spacing * 2)) / 3;

                                return Wrap(
                                  spacing: spacing,
                                  runSpacing: spacing,
                                  children: [
                                    SizedBox(
                                      width: buttonWidth,
                                      child: _buildBulkActionButton(
                                        onPressed: _isLoading
                                            ? null
                                            : _importFromCSV,
                                        icon: Icons.upload_file,
                                        label: context.tr(bn: 'CSV ইমপোর্ট', en: 'Import CSV'),
                                        backgroundColor: Colors.blue,
                                      ),
                                    ),
                                    SizedBox(
                                      width: buttonWidth,
                                      child: _buildBulkActionButton(
                                        onPressed: _isLoading
                                            ? null
                                            : _exportToCSV,
                                        icon: Icons.download,
                                        label: context.tr(bn: 'CSV এক্সপোর্ট', en: 'Export CSV'),
                                        backgroundColor: Colors.purple,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 16),

                            // Instructions
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.blue.shade200),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.tr(
                                      bn: 'বাল্ক অপারেশন নির্দেশনা:',
                                      en: 'Bulk Operations Instructions:',
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  ...adminBulkInstructionLines(
                                    Localizations.localeOf(context),
                                  ).map(Text.new),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Status Message
                    if (_message != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _isSuccess
                              ? Colors.green.shade100
                              : Colors.red.shade100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _isSuccess ? Colors.green : Colors.red,
                          ),
                        ),
                        child: Text(
                          _message!,
                          style: TextStyle(
                            color: _isSuccess
                                ? Colors.green.shade800
                                : Colors.red.shade800,
                          ),
                        ),
                      ),

                    // Loading Indicator
                    if (_isLoading)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(16.0),
                          child: CircularProgressIndicator(),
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
  }
}
