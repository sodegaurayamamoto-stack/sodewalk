import 'package:flutter/material.dart';
import '../services/device_service.dart';
import '../services/storage_service.dart';
import '../services/google_sheets_service.dart';

class OrderFormPage extends StatefulWidget {
  final String itemName;
  final int itemPoints;

  const OrderFormPage({super.key, required this.itemName, required this.itemPoints});

  @override
  State<OrderFormPage> createState() => _OrderFormPageState();
}

class _OrderFormPageState extends State<OrderFormPage> {
  static const List<String> _pickupLocations = [
    '袖ケ浦市役所',
    '長浦交流センター',
    '昭和交流センター',
    '根形交流センター',
    '平川交流センター',
  ];

  final StorageService _storage = StorageService();
  final GoogleSheetsService _sheets = GoogleSheetsService();
  final DeviceService _device = DeviceService();

  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();

  // 市外にお住まいの方
  bool _isOutOfCity = false;
  // 市内の方：true = 自宅で受け取る / false = 公共施設で受け取る
  bool _receiveAtHome = true;
  String? _selectedPickupLocation;
  bool _isSubmitting = false;

  // 「次回から入力を省略する」にチェックがあるか
  bool _saveForNext = false;
  // 端末に保存済みの入力内容があるか
  bool _hasSaved = false;

  // 住所を入力する場合（市内在住で、自宅で受け取る）
  bool get _needsAddress => !_isOutOfCity && _receiveAtHome;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  /// 保存済みの入力内容があれば、フォームに自動で入れる。
  Future<void> _loadSaved() async {
    final saved = await _device.loadSavedOrderInfo();
    if (!mounted || saved == null) return;
    setState(() {
      _nameController.text = saved.name;
      _addressController.text = saved.address;
      _phoneController.text = saved.phone;
      _isOutOfCity = saved.isOutOfCity;
      _receiveAtHome = saved.receiveAtHome;
      _selectedPickupLocation =
          _pickupLocations.contains(saved.pickupLocation) ? saved.pickupLocation : null;
      _saveForNext = true;
      _hasSaved = true;
    });
  }

  /// 保存した入力内容を削除し、フォームも空にする。
  Future<void> _deleteSaved() async {
    await _device.clearSavedOrderInfo();
    if (!mounted) return;
    setState(() {
      _nameController.clear();
      _addressController.clear();
      _phoneController.clear();
      _isOutOfCity = false;
      _receiveAtHome = true;
      _selectedPickupLocation = null;
      _saveForNext = false;
      _hasSaved = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('保存した入力内容を削除しました', style: TextStyle(fontSize: 16))),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 18)),
        backgroundColor: Colors.redAccent,
      ),
    );
  }

  Future<void> _submitOrder() async {
    if (_nameController.text.isEmpty || _phoneController.text.isEmpty) {
      _showError('すべての項目を入力してください');
      return;
    }

    if (_needsAddress) {
      if (_addressController.text.isEmpty) {
        _showError('すべての項目を入力してください');
        return;
      }
    } else if (_selectedPickupLocation == null) {
      _showError('受け取り場所を選択してください');
      return;
    }

    final confirmedLocation = await _showLocationConfirmDialog();
    if (!confirmedLocation) return;

    final confirmedDisclaimer = await _showDisclaimerDialog();
    if (!confirmedDisclaimer) return;

    setState(() => _isSubmitting = true);

    final pointBalance = await _storage.getPoints();
    final deviceId = await _device.getDeviceId();
    final success = await _sheets.submitOrder(
      name: _nameController.text,
      address: _needsAddress ? _addressController.text : '',
      phone: _phoneController.text,
      itemName: widget.itemName,
      itemPoints: widget.itemPoints,
      pickupLocation: _needsAddress ? '' : _selectedPickupLocation!,
      residence: _isOutOfCity ? '市外' : '市内',
      pointBalance: pointBalance,
      deviceId: deviceId,
    );

    if (!mounted) return;

    if (success) {
      await _storage.subtractPoints(widget.itemPoints);

      // 次回から入力を省略する：チェックありなら保存、なしなら保存内容を削除
      if (_saveForNext) {
        await _device.saveOrderInfo(SavedOrderInfo(
          name: _nameController.text,
          address: _addressController.text,
          phone: _phoneController.text,
          receiveAtHome: _receiveAtHome,
          isOutOfCity: _isOutOfCity,
          pickupLocation: _selectedPickupLocation ?? '',
        ));
      } else {
        await _device.clearSavedOrderInfo();
      }

      if (!mounted) return;
      _showSuccessDialog();
    } else if (GoogleSheetsService.lastOrderRevoked) {
      setState(() => _isSubmitting = false);
      _showRevokedDialog();
    } else {
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '送信失敗\n${GoogleSheetsService.lastDebugInfo}',
            style: const TextStyle(fontSize: 14),
          ),
          backgroundColor: Colors.redAccent,
          duration: const Duration(seconds: 10),
        ),
      );
    }
  }

  void _showRevokedDialog() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('この端末では交換できません', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: const Text(
          'この端末のデータは、機種変更で新しい端末へ引き継ぎ済みです。\n新しい端末のそでウォークから、交換してください。',
          style: TextStyle(fontSize: 16, height: 1.5),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white),
            child: const Text('OK', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<bool> _showLocationConfirmDialog() async {
    final screenWidth = MediaQuery.of(context).size.width;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('確認', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: screenWidth * 0.8,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '送信後、担当者よりお電話にて\n受け渡し日程をご連絡いたします。',
                style: TextStyle(fontSize: 16, height: 1.4, color: Colors.black87),
              ),
              const SizedBox(height: 12),
              Text(
                'お名前・ご住所（または受け取り場所）・電話番号に誤りがある場合、商品をお渡しできない可能性がありますので、入力内容をご確認ください。',
                style: TextStyle(fontSize: 14, height: 1.4, color: Colors.grey.shade700),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル', style: TextStyle(fontSize: 16, color: Colors.grey, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white),
            child: const Text('進む', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<bool> _showDisclaimerDialog() async {
    final screenWidth = MediaQuery.of(context).size.width;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('規格外品についてのご確認', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: screenWidth * 0.8,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '提供される野菜は規格外品のため、形や大きさにばらつきがある場合があります。',
                style: TextStyle(fontSize: 16, height: 1.5, color: Colors.black87),
              ),
              const SizedBox(height: 12),
              Text(
                '品質に関するクレームはお受けできません。ご了承いただける場合のみ交換をお申し込みください。',
                style: TextStyle(fontSize: 14, height: 1.5, color: Colors.grey.shade700),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('いいえ', style: TextStyle(fontSize: 16, color: Colors.grey, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white),
            child: const Text('同意して送信', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _showSuccessDialog() {
    final screenWidth = MediaQuery.of(context).size.width;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        content: SizedBox(
          width: screenWidth * 0.8,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 72),
              const SizedBox(height: 16),
              const Text(
                '交換の申請が完了しました',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.green),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              const Text(
                '担当者が内容を確認のうえ、お電話にて\n受け渡し日程をご連絡いたします。',
                style: TextStyle(fontSize: 18, height: 1.4),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  ),
                  child: const Text('ホームへ戻る', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  void _toggleOutOfCity() {
    setState(() {
      _isOutOfCity = !_isOutOfCity;
      _selectedPickupLocation = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: TextButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back, color: Colors.blueGrey, size: 28),
                label: const Text('戻る', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildInputFieldLabel('👤 お名前'),
                    _buildTextField(_nameController, '例：山田 太郎', TextInputType.text),

                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          Checkbox(
                            value: _isOutOfCity,
                            activeColor: Colors.orange,
                            onChanged: (value) => _toggleOutOfCity(),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: _toggleOutOfCity,
                              child: const Text(
                                '市外にお住まいの方はこちら',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 市内の方だけ：自宅か公共施設かを選ぶ
                    if (!_isOutOfCity) ...[
                      _buildInputFieldLabel('🎁 受け取り方法'),
                      Row(
                        children: [
                          Expanded(
                            child: _buildMethodButton(
                              label: '自宅で\n受け取る',
                              icon: Icons.home,
                              selected: _receiveAtHome,
                              onTap: () => setState(() {
                                _receiveAtHome = true;
                                _selectedPickupLocation = null;
                              }),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildMethodButton(
                              label: '公共施設で\n受け取る',
                              icon: Icons.account_balance,
                              selected: !_receiveAtHome,
                              onTap: () => setState(() => _receiveAtHome = false),
                            ),
                          ),
                        ],
                      ),
                    ],

                    if (_needsAddress) ...[
                      _buildInputFieldLabel('📍 ご住所'),
                      _buildTextField(_addressController, '例：袖ケ浦市坂戸市場1-2-3', TextInputType.text),
                    ] else ...[
                      _buildInputFieldLabel('📍 受け取り場所'),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade300, width: 2),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedPickupLocation,
                            hint: const Text('選択してください', style: TextStyle(fontSize: 20, color: Colors.grey)),
                            isExpanded: true,
                            icon: const Icon(Icons.arrow_drop_down, size: 36),
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 22, color: Colors.black87, fontWeight: FontWeight.bold),
                            onChanged: (newValue) => setState(() => _selectedPickupLocation = newValue),
                            items: _pickupLocations
                                .map((value) => DropdownMenuItem<String>(value: value, child: Text(value)))
                                .toList(),
                          ),
                        ),
                      ),
                    ],

                    _buildInputFieldLabel('📞 電話番号'),
                    _buildTextField(_phoneController, '例：09012345678', TextInputType.phone),

                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Checkbox(
                          value: _saveForNext,
                          activeColor: Colors.orange,
                          onChanged: (value) => setState(() => _saveForNext = value ?? false),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _saveForNext = !_saveForNext),
                            child: const Text(
                              '次回から入力を省略する',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 12),
                      child: Text(
                        'チェックすると、この端末に入力内容を保存します（交換が完了したときに保存されます）。',
                        style: TextStyle(fontSize: 13, height: 1.4, color: Colors.black54),
                      ),
                    ),
                    if (_hasSaved)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _deleteSaved,
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          label: const Text(
                            '保存した入力内容を削除する',
                            style: TextStyle(fontSize: 16, color: Colors.redAccent, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),

                    const SizedBox(height: 28),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.amber.shade300, width: 1.5),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline, color: Colors.amber.shade800, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'お名前・ご住所（または受け取り場所）・電話番号に誤りがある場合、商品をお渡しできない可能性があります。送信前に入力内容をご確認ください。',
                              style: TextStyle(fontSize: 14, height: 1.4, color: Colors.amber.shade900, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _submitOrder,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 22),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                              )
                            : const Text('交換を確定する', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMethodButton({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: selected ? Colors.orange.shade50 : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? Colors.orange : Colors.grey.shade300,
            width: selected ? 3 : 2,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, size: 34, color: selected ? Colors.orange : Colors.grey),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                height: 1.3,
                fontWeight: FontWeight.bold,
                color: selected ? Colors.black87 : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 12, top: 24),
      child: Text(label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87)),
    );
  }

  Widget _buildTextField(TextEditingController controller, String hint, TextInputType type) {
    return TextField(
      controller: controller,
      keyboardType: type,
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 20),
        filled: true,
        fillColor: Colors.grey.shade50,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade300, width: 2)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Colors.orange, width: 2.5)),
      ),
    );
  }
}
