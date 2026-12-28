from pathlib import Path
import runpy
import tempfile
import unittest

module = runpy.run_path(str(Path(__file__).resolve().parents[1] / 'watch.py'))


class WatchTest(unittest.TestCase):
    def test_batch_and_retry(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            src = app / 'src'
            src.mkdir()
            source = src / 'main.blood'
            source.write_text('a')
            builds = []

            def run():
                builds.append(source.read_text())
                if len(builds) == 1:
                    source.write_text('bad edit')
                return 1 if len(builds) == 1 else 0

            def edits():
                yield
                source.write_text('fixed')
                yield
                yield
                yield
                (app / 'unrelated').touch()
                yield
                (app / 'plasma.json').write_text('{}')
                yield
                yield
                source.rename(src / 'other.blood')
                source.write_text('new')
                yield
                yield

            steps = edits()
            with self.assertRaises(StopIteration):
                module['watch'](app, run, lambda _: next(steps))
            self.assertEqual(builds, ['a', 'fixed', 'fixed', 'new'])


if __name__ == '__main__':
    unittest.main()
