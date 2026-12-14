import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/backup_service.dart';
import '../services/device_service.dart';
import '../services/google_sheets_service.dart';
import '../services/storage_service.dart';

PreferredSizeWidget _transferAppBar(
  BuildContext context,
  String title, {
  bool showBack = true,
}) {
  return AppBar(
    backgroundColor: Colors.white,
    elevation: 0,
    automaticallyImplyLeading: false,
    leading: showBack
        ? IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.black, size: 32),
            onPressed: () => Navigator.pop(context),
          )
        : null,
    title: Text(
      title,
      style: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.bold,
        color: Colors.black87,
      ),
    ),
  );
}

Widget _bigButton({
  required IconData icon,
  required String label,
  required Color color,
  required VoidCallback? onTap,
}) {
  return SizedBox(
    width: double.infinity,
    child: ElevatedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 28),
      label: Text(
        label,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        textAlign: TextAlign.center,
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
  );
}

/// データ引き継ぎのメニュー画面。
class DataTransferPage extends StatelessWidget {
  const DataTransferPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _transferAppBar(context, 'データ引き継ぎ設定'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 12),
            _bigButton(
              icon: Icons.upload,
              label: '機種変更：データを引き継ぐ\n（古い端末で、コードを発行）',
              color: Colors.orange,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const IssueTransferPage(),
                ),
              ),
            ),
            const SizedBox(height: 24),
            _bigButton(
              icon: Icons.download,
              label: 'コードを入力して受け取る\n（新しい端末で）',
              color: Colors.blueGrey,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const RedeemTransferPage(),
                ),
              ),
            ),
            const SizedBox(height: 32),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                '機種変更のときの手順です。\n\n'
                '① 古い端末で「データを引き継ぐ」を押し、8桁のコードを発行します。発行後、古い端末のデータは消えます。\n\n'
                '② 新しい端末で「コードを入力して受け取る」を押し、8桁のコードを入力します。\n\n'
                'コードは1回しか使えません。人に教えないでください。',
                style: TextStyle(fontSize: 15, height: 1.6, color: Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 引き継ぎコードを発行する画面（古い端末）。
class IssueTransferPage extends StatefulWidget {
  const IssueTransferPage({super.key});

  @override
  State<IssueTransferPage> createState() => _IssueTransferPageState();
}

class _IssueTransferPageState extends State<IssueTransferPage> {
  final BackupService _backup = BackupService();
  final DeviceService _device = DeviceService();
  final StorageService _storage = StorageService();
  final GoogleSheetsService _sheets = GoogleSheetsService();

  // 0: 注意の画面 / 2: コード表示
  int _stage = 0;
  bool _isBusy = false;
  bool _checked = false;
  String _code = '';
  String? _error;

  String _issueErrorMessage(String status) {
    switch (status) {
      case 'locked':
        return '発行の回数が多すぎます。しばらくしてから、もう一度お試しください。\nこの端末のデータは消えていません。';
      case 'busy':
        return '混み合っています。少し待ってから、もう一度お試しください。\nこの端末のデータは消えていません。';
      case 'network':
        return '通信できませんでした。電波の良い場所で、もう一度お試しください。\nこの端末のデータは消えていません。';
      case 'revoked':
        return 'この端末は、すでに引き継ぎ済みのため、発行できません。';
      default:
        return 'うまくいきませんでした。もう一度お試しください。\nこの端末のデータは消えていません。';
    }
  }

  Future<void> _issue() async {
    setState(() {
      _isBusy = true;
      _error = null;
    });

    final payload = await _backup.exportData();
    final rawPoints = await _storage.getPoints();
    final points = rawPoints.clamp(0, 100000);
    final deviceId = await _device.getDeviceId();

    final result = await _sheets.issueTransfer(
      deviceId: deviceId,
      points: points,
      payload: payload,
    );

    if (!mounted) return;

    if (result.isSuccess) {
      setState(() {
        _code = result.code;
        _stage = 2;
        _isBusy = false;
      });
    } else {
      setState(() {
        _error = _issueErrorMessage(result.status);
        _isBusy = false;
      });
    }
  }

  Future<void> _finish() async {
    setState(() {
      _isBusy = true;
      _error = null;
    });

    try {
      await _backup.clearAllLocalData();
      await _device.regenerateDeviceId();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'データの消去に失敗しました。もう一度、押してください。';
        _isBusy = false;
      });
      return;
    }

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'この端末のデータを消去しました',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          '新しい端末のそでウォークで、控えた8桁のコードを入力してください。',
          style: TextStyle(fontSize: 16, height: 1.5),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
            child: const Text(
              'OK',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  String get _displayCode {
    if (_code.length == 8) {
      return '${_code.substring(0, 4)} ${_code.substring(4)}';
    }
    return _code;
  }

  Widget _buildWarningStage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.red.shade300, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        color: Colors.red.shade700, size: 30),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'この端末のデータは消去されます',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.red.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'コードを発行したあと、この端末のポイント・歩数・ガウラ図鑑・保存した入力内容は消えます。\n\n'
                  '8桁のコードは、人に教えず、絶対に忘れないでください。\n\n'
                  'コードを知っている人は、あなたのデータを受け取れます。',
                  style: TextStyle(fontSize: 16, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          if (_error != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _error!,
                style: const TextStyle(fontSize: 15, height: 1.5),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (_isBusy)
            const Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(),
            )
          else
            _bigButton(
              icon: Icons.key,
              label: 'コードを発行する',
              color: Colors.redAccent,
              onTap: _issue,
            ),
        ],
      ),
    );
  }

  Widget _buildCodeStage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Text(
            'あなたの引き継ぎコード',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 24),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.orange, width: 3),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                SelectableText(
                  _displayCode,
                  style: const TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 4,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: _code));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('コピーしました', style: TextStyle(fontSize: 16)),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy),
                  label: const Text('コードをコピー', style: TextStyle(fontSize: 16)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.amber.shade300, width: 1.5),
            ),
            child: Text(
              '新しい端末のそでウォークで、このコードを入力してください。\n\n'
              '8桁のコードは、人に教えず、絶対に忘れないでください。',
              style: TextStyle(
                fontSize: 15,
                height: 1.5,
                color: Colors.amber.shade900,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 12),
          CheckboxListTile(
            value: _checked,
            onChanged: _isBusy
                ? null
                : (v) => setState(() => _checked = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'コードを控えました',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            contentPadding: EdgeInsets.zero,
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(fontSize: 15, color: Colors.redAccent),
            ),
          ],
          const SizedBox(height: 12),
          if (_isBusy)
            const CircularProgressIndicator()
          else
            _bigButton(
              icon: Icons.delete_forever,
              label: 'この端末のデータを消去して完了',
              color: Colors.redAccent,
              onTap: _checked ? _finish : null,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _stage != 2,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: _transferAppBar(
          context,
          'データを引き継ぐ',
          showBack: _stage != 2 && !_isBusy,
        ),
        body: _stage == 2 ? _buildCodeStage() : _buildWarningStage(),
      ),
    );
  }
}

/// 引き継ぎコードを入力して受け取る画面（新しい端末）。
class RedeemTransferPage extends StatefulWidget {
  const RedeemTransferPage({super.key});

  @override
  State<RedeemTransferPage> createState() => _RedeemTransferPageState();
}

class _RedeemTransferPageState extends State<RedeemTransferPage> {
  final BackupService _backup = BackupService();
  final DeviceService _device = DeviceService();
  final GoogleSheetsService _sheets = GoogleSheetsService();
  final TextEditingController _controller = TextEditingController();

  bool _isBusy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _redeemErrorMessage(String status) {
    switch (status) {
      case 'invalid':
        return 'コードが違います。8桁の数字を、もう一度確認してください。';
      case 'used':
        return 'このコードは、すでに使われています。';
      case 'locked':
        return '入力ミスが多いため、しばらく使えません。1時間ほどあけて、もう一度お試しください。';
      case 'busy':
        return '混み合っています。少し待ってから、もう一度お試しください。';
      case 'network':
        return '通信できませんでした。電波の良い場所で、もう一度お試しください。';
      default:
        return 'うまくいきませんでした。もう一度お試しください。';
    }
  }

  Future<bool?> _confirmOverwrite() {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '確認',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'この端末の現在のポイント・歩数データは上書きされます。元に戻すことはできません。続けますか？',
          style: TextStyle(fontSize: 16, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'キャンセル',
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            child: const Text(
              '上書きする',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _redeem() async {
    final code = _controller.text.trim();
    if (code.length != 8) {
      setState(() => _error = '8桁の数字を入力してください。');
      return;
    }

    final confirmed = await _confirmOverwrite();
    if (confirmed != true) return;
    if (!mounted) return;

    setState(() {
      _isBusy = true;
      _error = null;
    });

    final deviceId = await _device.getDeviceId();
    final result = await _sheets.redeemTransfer(code: code, deviceId: deviceId);

    if (!mounted) return;

    if (!result.isSuccess) {
      setState(() {
        _error = _redeemErrorMessage(result.status);
        _isBusy = false;
      });
      return;
    }

    final ok = await _backup.importData(result.payload);
    if (!mounted) return;

    if (!ok) {
      setState(() {
        _error = 'データの取り込みに失敗しました。コード（$code）を控えて、事務局へご連絡ください。';
        _isBusy = false;
      });
      return;
    }

    // 古い端末と同じ端末でコードを入力した場合に備えて、端末IDを新しくする
    await _device.regenerateDeviceId();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('データを引き継ぎました！', style: TextStyle(fontSize: 16)),
        backgroundColor: Colors.green,
      ),
    );
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _transferAppBar(context, 'コードを入力して受け取る'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Text(
              '古い端末に表示された、8桁のコードを入力してください。',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, height: 1.5),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _controller,
              enabled: !_isBusy,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(8),
              ],
              style: const TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.bold,
                letterSpacing: 4,
              ),
              decoration: InputDecoration(
                hintText: '00000000',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    color: Colors.red.shade800,
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (_isBusy)
              const Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(),
              )
            else
              _bigButton(
                icon: Icons.check_circle,
                label: '引き継ぐ',
                color: Colors.orange,
                onTap: _redeem,
              ),
          ],
        ),
      ),
    );
  }
}
