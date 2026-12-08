import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/livestock.dart';
import '../models/records.dart';
import '../services/database_helper.dart';

class SheepScreen extends StatefulWidget {
  final VoidCallback? onDataChanged;

  const SheepScreen({super.key, this.onDataChanged});

  static void showAddDialog(BuildContext context, VoidCallback onDataChanged) {
    _showFormDialog(context, null, onDataChanged);
  }

  static void _showFormDialog(
      BuildContext context, Livestock? existing, VoidCallback onDataChanged) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => _LivestockFormDialog(
        existing: existing,
        onSaved: onDataChanged,
      ),
    );
  }

  @override
  State<SheepScreen> createState() => _SheepScreenState();
}

class _SheepScreenState extends State<SheepScreen> {
  List<Livestock> _livestock = [];
  List<Pen> _pens = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _filterHealth = 'Semua Status';
  String _filterSpecies = 'Semua Jenis';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final livestock = await DatabaseHelper.instance.getAllLivestock();
      final pens = await DatabaseHelper.instance.getAllPens();
      if (mounted) {
        setState(() {
          _livestock = livestock;
          _pens = pens;
        });
      }
    } catch (e) {
      debugPrint('Error loading data: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Livestock> get _filteredLivestock {
    return _livestock.where((animal) {
      final matchesSearch = animal.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          animal.id.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          animal.breed.toLowerCase().contains(_searchQuery.toLowerCase());
      
      final matchesHealth = _filterHealth == 'Semua Status' || animal.healthStatus == _filterHealth;
      final matchesSpecies = _filterSpecies == 'Semua Jenis' || animal.species == _filterSpecies;

      return matchesSearch && matchesHealth && matchesSpecies;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF14532D);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadData,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Data Domba',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF163321),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Katalog & status rekam medis',
                            style: TextStyle(fontSize: 12, color: Color(0xFF718276)),
                          ),
                        ],
                      ),
                      FilledButton.icon(
                        onPressed: () => SheepScreen._showFormDialog(context, null, _loadData),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Tambah'),
                        style: FilledButton.styleFrom(
                          backgroundColor: green,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Column(
                    children: [
                      TextField(
                        onChanged: (val) => setState(() => _searchQuery = val),
                        decoration: InputDecoration(
                          hintText: 'Cari nama, ID, atau ras domba...',
                          prefixIcon: const Icon(Icons.search, color: green),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: Color(0xFFE4ECE4)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: Color(0xFFE4ECE4)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFE4ECE4)),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _filterSpecies,
                                  isExpanded: true,
                                  style: const TextStyle(fontSize: 13, color: Color(0xFF163321)),
                                  items: const [
                                    DropdownMenuItem(value: 'Semua Jenis', child: Text('Semua Jenis')),
                                    DropdownMenuItem(value: 'Domba', child: Text('Domba')),
                                    DropdownMenuItem(value: 'Kambing', child: Text('Kambing')),
                                    DropdownMenuItem(value: 'Sapi', child: Text('Sapi')),
                                  ],
                                  onChanged: (val) => setState(() => _filterSpecies = val!),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFE4ECE4)),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _filterHealth,
                                  isExpanded: true,
                                  style: const TextStyle(fontSize: 13, color: Color(0xFF163321)),
                                  items: const [
                                    DropdownMenuItem(value: 'Semua Status', child: Text('Semua Status')),
                                    DropdownMenuItem(value: 'Sehat', child: Text('Sehat')),
                                    DropdownMenuItem(value: 'Sakit', child: Text('Sakit')),
                                    DropdownMenuItem(value: 'Pantau', child: Text('Pantau')),
                                  ],
                                  onChanged: (val) => setState(() => _filterHealth = val!),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${_filteredLivestock.length} ekor terdaftar',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF55705D),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_isLoading)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_filteredLivestock.isEmpty)
                const SliverFillRemaining(
                  child: Center(
                    child: Text(
                      'Tidak ada data domba ditemukan.',
                      style: TextStyle(color: Color(0xFF718276)),
                    ),
                  ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final animal = _filteredLivestock[index];
                      final isHealthy = animal.healthStatus == 'Sehat';

                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFE4ECE4)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.02),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDCFCE7),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(Icons.pets, color: green, size: 24),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              animal.name,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF163321),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF1F5F9),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              animal.id,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF64748B),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${animal.breed} (${animal.species})',
                                        style: const TextStyle(fontSize: 12, color: Color(0xFF718276)),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.more_vert, color: Color(0xFF64748B)),
                                  onPressed: () {
                                    _showOptionsMenu(context, animal);
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: _InfoChip(
                                    icon: Icons.male_rounded,
                                    label: animal.sex,
                                    color: animal.sex == 'Jantan' ? const Color(0xFF2563EB) : const Color(0xFFDB2777),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _InfoChip(
                                    icon: Icons.home_work_outlined,
                                    label: animal.pen,
                                    color: const Color(0xFFD97706),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _InfoChip(
                                    icon: Icons.monitor_weight_outlined,
                                    label: animal.weight != null ? '${animal.weight} kg' : '-',
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _InfoChip(
                                    icon: Icons.medical_services_outlined,
                                    label: animal.healthStatus,
                                    color: isHealthy ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                    childCount: _filteredLivestock.length,
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }

  void _showOptionsMenu(BuildContext context, Livestock animal) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit Data'),
              onTap: () {
                Navigator.pop(ctx);
                SheepScreen._showFormDialog(context, animal, _loadData);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('Hapus Domba', style: TextStyle(color: Colors.red)),
              onTap: () async {
                Navigator.pop(ctx);
                _confirmDelete(context, animal);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Livestock animal) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Domba?'),
        content: Text('Data ${animal.name} akan dihapus dari sistem.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await DatabaseHelper.instance.softDeleteLivestock(animal.id);
      _loadData();
    }
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _InfoChip({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── FORM DIALOG (FITUR SIMPAN DATA) ─────────────────────────────────────────

class _LivestockFormDialog extends StatefulWidget {
  final Livestock? existing;
  final VoidCallback onSaved;

  const _LivestockFormDialog({this.existing, required this.onSaved});

  @override
  State<_LivestockFormDialog> createState() => _LivestockFormDialogState();
}

class _LivestockFormDialogState extends State<_LivestockFormDialog> {
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;

  late TextEditingController _nameController;
  late TextEditingController _breedController;
  late TextEditingController _weightController;

  String _species = 'Domba';
  String _sex = 'Jantan';
  String _healthStatus = 'Sehat';
  String? _selectedPen;
  DateTime _birthDate = DateTime.now();

  List<Pen> _pens = [];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _breedController = TextEditingController(text: widget.existing?.breed ?? '');
    _weightController = TextEditingController(text: widget.existing?.weight?.toString() ?? '');
    
    if (widget.existing != null) {
      _species = widget.existing!.species;
      _sex = widget.existing!.sex;
      _healthStatus = widget.existing!.healthStatus;
      _selectedPen = widget.existing!.pen;
      _birthDate = widget.existing!.birthDate;
    }

    _loadPens();
  }

  Future<void> _loadPens() async {
    final pens = await DatabaseHelper.instance.getAllPens();
    if (mounted) {
      setState(() {
        _pens = pens;
        if (_selectedPen == null && pens.isNotEmpty) {
          _selectedPen = pens.first.name;
        }
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _breedController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    if (_pens.isEmpty || _selectedPen == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tambahkan kandang terlebih dahulu sebelum menambah domba.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final livestock = Livestock(
        id: widget.existing?.id ?? 'SM-${const Uuid().v4().substring(0, 4).toUpperCase()}',
        name: _nameController.text.trim(),
        species: _species,
        breed: _breedController.text.trim(),
        sex: _sex,
        birthDate: _birthDate,
        healthStatus: _healthStatus,
        pen: _selectedPen!,
        statusSync: SyncStatus.pending,
        updatedAt: DateTime.now(),
        weight: _weightController.text.isNotEmpty ? double.tryParse(_weightController.text) : null,
      );

      if (widget.existing == null) {
        await DatabaseHelper.instance.insertLivestock(livestock);
      } else {
        await DatabaseHelper.instance.updateLivestock(livestock);
      }

      if (mounted) {
        Navigator.pop(context);
        widget.onSaved();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Data domba berhasil disimpan.'),
            backgroundColor: Color(0xFF16A34A),
          ),
        );
      }
    } catch (e) {
      debugPrint('[LivestockForm] Gagal menyimpan data: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan data: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 600;
    
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        widget.existing == null ? 'Tambah Domba Baru' : 'Edit Data Domba',
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
      ),
      content: SizedBox(
        width: isMobile ? double.maxFinite : 400,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'Nama Domba *'),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Nama wajib diisi' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _breedController,
                  decoration: const InputDecoration(labelText: 'Ras / Breed *'),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Ras wajib diisi' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedPen,
                  decoration: const InputDecoration(labelText: 'Kandang *'),
                  items: _pens.map((p) => DropdownMenuItem(value: p.name, child: Text(p.name))).toList(),
                  onChanged: (v) => setState(() => _selectedPen = v),
                  validator: (v) => v == null ? 'Pilih kandang' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _species,
                        decoration: const InputDecoration(labelText: 'Jenis *'),
                        items: const [
                          DropdownMenuItem(value: 'Domba', child: Text('Domba')),
                          DropdownMenuItem(value: 'Kambing', child: Text('Kambing')),
                          DropdownMenuItem(value: 'Sapi', child: Text('Sapi')),
                        ],
                        onChanged: (v) => setState(() => _species = v!),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _sex,
                        decoration: const InputDecoration(labelText: 'Kelamin *'),
                        items: const [
                          DropdownMenuItem(value: 'Jantan', child: Text('Jantan')),
                          DropdownMenuItem(value: 'Betina', child: Text('Betina')),
                        ],
                        onChanged: (v) => setState(() => _sex = v!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _healthStatus,
                        decoration: const InputDecoration(labelText: 'Kesehatan *'),
                        items: const [
                          DropdownMenuItem(value: 'Sehat', child: Text('Sehat')),
                          DropdownMenuItem(value: 'Sakit', child: Text('Sakit')),
                          DropdownMenuItem(value: 'Pantau', child: Text('Pantau')),
                        ],
                        onChanged: (v) => setState(() => _healthStatus = v!),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _weightController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Berat (kg)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tanggal Lahir *', style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
                  subtitle: Text(
                    '${_birthDate.day}/${_birthDate.month}/${_birthDate.year}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF163321)),
                  ),
                  trailing: const Icon(Icons.calendar_month, color: Color(0xFF14532D)),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _birthDate,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) setState(() => _birthDate = picked);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF14532D),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Text('Simpan'),
        ),
      ],
    );
  }
}