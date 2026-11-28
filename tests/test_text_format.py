"""Run with python -m unittest discover -s tests; no Qt installation needed."""
import importlib.util
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class FormatTests(unittest.TestCase):
    def setUp(self):
        self.modules = []
        for variant in ('PyQt5', 'PyQt6'):
            spec = importlib.util.spec_from_file_location(variant, ROOT / variant / 'text_format.py')
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            self.modules.append(module)

    def test_round_trips(self):
        cases = [b'', 'hello 😀\n'.encode(), b'hello\r\nworld\r\n',
                 b'\xef\xbb\xbfhello\r\n',
                 b'\xff\xfe' + 'hello 😀\r\n'.encode('utf-16-le'),
                 b'\xfe\xff' + 'hello 😀\r'.encode('utf-16-be'),
                 b'caf\xe9\r', b'caf\xe9\r\n']
        for module in self.modules:
            for raw in cases:
                with self.subTest(module=module.__name__, raw=raw):
                    text, encoding, ending = module.decode_text(raw)
                    self.assertNotIn('\r', text)
                    self.assertEqual(module.encode_text(text, encoding, ending), raw)

    def test_mixed_endings(self):
        for module in self.modules:
            for raw, expected, ending in [
                (b'a\nb\rc\r\nd', b'a\r\nb\r\nc\r\nd', '\r\n'),
                (b'a\nb\rc\nd', b'a\rb\rc\rd', '\r'),
                (b'a\nb\nc\nd\r\n', b'a\r\nb\r\nc\r\nd\r\n', '\r\n'),
            ]:
                text, encoding, actual = module.decode_text(raw)
                self.assertEqual(actual, ending)
                self.assertEqual(module.encode_text(text, encoding, actual), expected)

    def test_defaults(self):
        for module in self.modules:
            self.assertEqual(module.decode_text(b'hello'), ('hello', 'utf-8', '\n'))
            self.assertEqual(module.encode_text('😀\n'), '😀\n'.encode())

    def test_unrepresentable_can_convert(self):
        for module in self.modules:
            text, encoding, ending = module.decode_text(b'caf\xe9\r\n')
            with self.assertRaises(UnicodeEncodeError):
                module.encode_text(text + '😀', encoding, ending)
            self.assertEqual(module.encode_text(text + '😀', 'utf-8', ending), 'café\r\n😀'.encode())

    def test_binary(self):
        for module in self.modules:
            for raw in (b'abc\0def', b'\xff\xfe' + 'a\0b'.encode('utf-16-le'),
                        b'\xfe\xff' + 'a\0b'.encode('utf-16-be')):
                with self.assertRaises(ValueError):
                    module.decode_text(raw)
            with self.assertRaises(ValueError):
                module.encode_text('a\0b')

    def test_malformed_utf16(self):
        for module in self.modules:
            for raw in (b'\xff\xfea', b'\xfe\xffa'):
                with self.assertRaises(ValueError):
                    module.decode_text(raw)

    def test_size_boundary(self):
        for module in self.modules:
            raw = b'a' * module.MAX_FILE_BYTES
            self.assertEqual(len(module.decode_text(raw)[0]), module.MAX_FILE_BYTES)
            self.assertEqual(module.encode_text(raw.decode()), raw)
            with self.assertRaises(ValueError):
                module.decode_text(raw + b'a')
            with self.assertRaises(ValueError):
                module.encode_text(raw.decode() + 'a')
            with self.assertRaises(ValueError):
                module.encode_text(raw.decode(), 'utf-8-sig')

    def test_bounded_file_read(self):
        for module in self.modules:
            with tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / 'note.txt'
                raw = b'\xef\xbb\xbfhello\r\n'
                path.write_bytes(raw)
                self.assertEqual(module.encode_text(*module.read_text(path)), raw)
                with path.open('wb') as stream:
                    stream.truncate(module.MAX_FILE_BYTES + 1)
                with self.assertRaises(ValueError):
                    module.read_text(path)
                self.assertEqual(path.stat().st_size, module.MAX_FILE_BYTES + 1)

    def test_variant_helpers_stay_identical(self):
        self.assertEqual((ROOT / 'PyQt5/text_format.py').read_bytes(),
                         (ROOT / 'PyQt6/text_format.py').read_bytes())


if __name__ == '__main__':
    unittest.main()
