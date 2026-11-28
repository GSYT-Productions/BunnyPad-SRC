"""Exercise actual editor file methods with stdlib stand-ins, without importing Qt."""
import ast
import importlib.util
import os
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock

ROOT = Path(__file__).resolve().parents[1]


class FileActionTests(unittest.TestCase):
    def editors(self, path, text='unchanged'):
        for variant in ('PyQt5', 'PyQt6'):
            spec = importlib.util.spec_from_file_location('text_format', ROOT / variant / 'text_format.py')
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            tree = ast.parse((ROOT / variant / 'main.py').read_text())
            cls = next(n for n in tree.body if isinstance(n, ast.ClassDef) and n.name == 'Notepad')
            methods = [n for n in cls.body if isinstance(n, ast.FunctionDef)
                       and n.name in ('open_file', 'save_file', 'save_file_as')]
            messages = SimpleNamespace(StandardButton=SimpleNamespace(Yes=1, No=2),
                                       question=Mock(return_value=2), critical=Mock())
            namespace = dict(read_text=module.read_text, encode_text=module.encode_text,
                             os=os, APP_NAME='BunnyPad', tr=lambda x: x,
                             FILE_FILTERS={'open': '', 'save': ''}, QMessageBox=messages,
                             QFileDialog=SimpleNamespace(getOpenFileName=lambda *a: (str(path), ''),
                                                         getSaveFileName=lambda *a: (str(path), '')),
                             QApplication=SimpleNamespace(processEvents=lambda: None))
            exec(compile(ast.Module(body=methods, type_ignores=[]), str(ROOT / variant / 'main.py'), 'exec'), namespace)
            document = SimpleNamespace(setModified=Mock())
            editor = SimpleNamespace(file_path=str(path), file_encoding='utf-8', line_ending='\n',
                                     unsaved_changes_flag=False, tr=lambda x: x,
                                     textedit=SimpleNamespace(toPlainText=lambda: text,
                                                              setPlainText=Mock(), document=lambda: document),
                                     statusBar=lambda: SimpleNamespace(showMessage=Mock()),
                                     setWindowTitle=Mock(), update_statusbar=Mock())
            for name in ('open_file', 'save_file', 'save_file_as'):
                setattr(editor, name, namespace[name].__get__(editor))
            yield editor, messages

    def test_rejected_open_leaves_buffer_and_path(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'binary'
            for oversize in (False, True):
                if oversize:
                    with path.open('wb') as stream:
                        stream.truncate(16 * 1024 * 1024 + 1)
                else:
                    path.write_bytes(b'a\0b')
                for editor, messages in self.editors(path):
                    editor.file_path = 'previous.txt'
                    editor.open_file()
                    editor.textedit.setPlainText.assert_not_called()
                    self.assertEqual(editor.file_path, 'previous.txt')
                    messages.critical.assert_called_once()

    def test_open_retains_format(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'note'
            path.write_bytes(b'\xfe\xff' + 'hello 😀\r\n'.encode('utf-16-be'))
            for editor, messages in self.editors(path):
                editor.open_file()
                editor.textedit.setPlainText.assert_called_once_with('hello 😀\n')
                self.assertEqual((editor.file_encoding, editor.line_ending), ('utf-16-be', '\r\n'))
                messages.critical.assert_not_called()

    def test_cancel_conversion_does_not_touch_file(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'note'
            for editor, messages in self.editors(path, 'café 😀\n'):
                path.write_bytes(b'original')
                editor.file_encoding = 'latin-1'
                self.assertFalse(editor.save_file())
                self.assertEqual(path.read_bytes(), b'original')
                self.assertEqual(editor.file_encoding, 'latin-1')
                messages.question.assert_called_once()

    def test_accept_conversion(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'note'
            for editor, messages in self.editors(path, 'café 😀\n'):
                editor.file_encoding, editor.line_ending = 'latin-1', '\r\n'
                messages.question.return_value = 1
                self.assertTrue(editor.save_file())
                self.assertEqual(path.read_bytes(), 'café 😀\r\n'.encode())
                self.assertEqual(editor.file_encoding, 'utf-8')

    def test_oversize_save_does_not_touch_file(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'note'
            for editor, messages in self.editors(path, 'a' * (16 * 1024 * 1024 + 1)):
                path.write_bytes(b'original')
                self.assertFalse(editor.save_file())
                self.assertEqual(path.read_bytes(), b'original')
                messages.critical.assert_called_once()

    def test_failed_save_as_restores_path(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'new'
            for editor, messages in self.editors(path, '😀'):
                editor.file_path, editor.file_encoding = 'previous.txt', 'latin-1'
                self.assertFalse(editor.save_file_as())
                self.assertEqual(editor.file_path, 'previous.txt')
                self.assertFalse(path.exists())
