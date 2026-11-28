"""Optional offscreen regressions, each Qt binding runs in its own process."""
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[1]
VARIANT = os.environ.get('BUNNYPAD_TEST_VARIANT')


@unittest.skipIf(VARIANT is not None, 'child process')
class BindingProcesses(unittest.TestCase):
    def run_binding(self, variant):
        try:
            available = importlib.util.find_spec(variant + '.QtWidgets')
        except ModuleNotFoundError:
            available = None
        if available is None:
            self.skipTest(variant + ' is not installed')
        env = dict(os.environ, QT_QPA_PLATFORM='offscreen', BUNNYPAD_TEST_VARIANT=variant)
        result = subprocess.run([sys.executable, str(Path(__file__).resolve())],
                                env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_pyqt5(self):
        self.run_binding('PyQt5')

    def test_pyqt6(self):
        self.run_binding('PyQt6')


@unittest.skipUnless(VARIANT, 'run inside binding subprocess')
class RuntimeRegressions(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        sys.path.insert(0, str(ROOT / VARIANT))
        import main
        cls.m = main
        cls.app = main.QApplication([])

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.m.BUNNYPAD_TEMP = Path(self.temp.name)
        self.m.DIRTY_FILE = str(Path(self.temp.name) / 'dirty')
        self.m.STATE_FILE = str(Path(self.temp.name) / 'state.json')
        self.window = self.m.Notepad()
        self.window.autoSaveTimer.stop()

    def tearDown(self):
        self.window.hide()
        self.window.deleteLater()
        self.app.processEvents()

    def test_egg_constructs(self):
        egg = self.m.alan_walker_wia_egg(self.window)
        self.assertIsNotNone(egg)

    def test_android_paths_and_recursive_copy(self):
        with patch.object(self.m, 'IS_ANDROID', True):
            self.assertIsInstance(self.m.get_writable_base_dir(), Path)
        source = Path(self.temp.name) / 'source'
        (source / 'nested').mkdir(parents=True)
        (source / 'nested/note.txt').write_text('hello')
        target = Path(self.temp.name) / 'target'
        self.m.copy_qt_resource_tree(str(source), target)
        self.assertEqual((target / 'nested/note.txt').read_text(), 'hello')

    def test_startup_uses_previous_marker(self):
        self.window.cleanupTemp()
        with patch.object(self.m.Notepad, 'restoreSession') as restore:
            fresh = self.m.Notepad()
            fresh.autoSaveTimer.stop()
            restore.assert_not_called()
            interrupted = self.m.Notepad()
            interrupted.autoSaveTimer.stop()
            restore.assert_called_once()
            fresh.hide(); interrupted.hide()
            fresh.deleteLater(); interrupted.deleteLater()

    def test_clean_exit_clears_state(self):
        self.window.textedit.setPlainText('hello')
        self.window.autoSave()
        self.assertTrue(Path(self.m.STATE_FILE).exists())
        self.window.cleanupTemp()
        self.assertFalse(Path(self.m.DIRTY_FILE).exists())
        self.assertFalse(Path(self.m.STATE_FILE).exists())
        self.assertFalse(list(Path(self.temp.name).glob('*.bptmp')))

    def test_autosave_hex_roundtrip(self):
        text = '  hello 😀\n\nworld\t '
        self.window.textedit.setPlainText(text)
        self.window.autoSave()
        self.window.textedit.clear()
        self.window.restoreSession()
        self.assertEqual(self.window.textedit.toPlainText(), text)

    def test_pdf_retains_source_lines(self):
        pdf = Mock()
        with patch.object(self.m, 'FPDF', return_value=pdf):
            self.assertTrue(self.m.save_as_pdf('  hello  world\n\nlast\tline\n', 'note.pdf'))
        self.assertEqual([call.kwargs['txt'] for call in pdf.multi_cell.call_args_list],
                         ['  hello  world', ' ', 'last\tline', ' '])

    def test_pdf_failures_are_visible(self):
        with patch.object(self.m.QFileDialog, 'getSaveFileName', return_value=('note.pdf', '')), \
             patch.object(self.m, 'save_as_pdf', return_value=False), \
             patch.object(self.m.QMessageBox, 'critical') as critical:
            self.window.print_to_pdf()
            critical.assert_called_once()

    def test_real_pdf_export(self):
        if self.m.FPDF is None:
            self.skipTest('fpdf is not installed')
        target = Path(self.temp.name) / 'note.pdf'
        self.assertTrue(self.m.save_as_pdf('first\n\n  indented\nlast', str(target)))
        self.assertTrue(target.read_bytes().startswith(b'%PDF'))

    def test_replace_terminates_and_is_one_undo(self):
        for old, new, source, expected in [('a', 'aa', 'a a', 'aa aa'),
                                           ('a', 'a', 'a a', 'a a'),
                                           ('a', '', 'aaa', ''),
                                           (' ', '_', 'a b', 'a_b')]:
            self.window.textedit.setPlainText(source)
            with patch.object(self.m.QMessageBox, 'warning'), \
                 patch.object(self.m.QMessageBox, 'information'), \
                 patch.object(self.m.QInputDialog, 'getText', side_effect=[(old, True), (new, True)]):
                self.window.replace_function()
            self.assertEqual(self.window.textedit.toPlainText(), expected)
            self.window.textedit.undo()
            self.assertEqual(self.window.textedit.toPlainText(), source)
        action = next(a for a in self.window.findChildren(self.m.QAction)
                      if a.shortcut().toString() == 'Ctrl+H')
        with patch.object(self.m.QMessageBox, 'warning') as warning, \
             patch.object(self.m.QInputDialog, 'getText', return_value=('', False)):
            action.trigger()
            warning.assert_called_once()

    def test_update_worker_reuse_and_wait(self):
        worker = Mock()
        worker.isRunning.return_value = True
        self.window.update_thread = worker
        with patch.object(self.m, 'update_checker') as factory:
            self.window.check_for_updates()
            factory.assert_not_called()
            worker.isRunning.return_value = False
            self.window.check_for_updates()
            factory.return_value.start.assert_called_once()
        self.window.update_thread = worker
        self.window.cleanupTemp()
        worker.wait.assert_called_once()
        class ShortWorker(self.m.QThread):
            def run(self):
                self.msleep(20)
        real_worker = ShortWorker()
        self.window.update_thread = real_worker
        real_worker.start()
        self.window.cleanupTemp()
        self.assertFalse(real_worker.isRunning())

    def test_print_errors_are_visible(self):
        with patch.object(self.m, 'QPrintDialog', side_effect=RuntimeError('printer unavailable')), \
             patch.object(self.m.QMessageBox, 'critical') as critical:
            self.window.file_print()
            self.assertIn('printer unavailable', critical.call_args.args[2])


def load_tests(loader, tests, pattern):
    cls = RuntimeRegressions if VARIANT else BindingProcesses
    return loader.loadTestsFromTestCase(cls)


if __name__ == '__main__':
    unittest.main()
