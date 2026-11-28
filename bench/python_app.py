# SPDX-License-Identifier: Apache-2.0
"""Instrument original Python main; dialog inputs/acknowledgements only are adapted."""
import sys, os, time, importlib.util, resource, csv, pathlib
binding, fixture_root, source = sys.argv[1:]
sys.path.insert(0, str(pathlib.Path(source).parent))
spec=importlib.util.spec_from_file_location("reference_bunnypad",source)
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
QtCore=importlib.import_module(binding+".QtCore")
QtGui=importlib.import_module(binding+".QtGui")
app=m.QApplication([sys.argv[0]]);app.setApplicationName("BunnyPadBenchmark");app.setOrganizationName("BunnyPadBenchmark")
style=m.load_stylesheet()
if style: app.setStyleSheet(style)
else: app.setStyle("Fusion")
writer=csv.writer(sys.stdout)
def row(s,f,n,v,u="ms"):
    writer.writerow([s,f,n,format(v,".6f"),u]);sys.stdout.flush()
def rss(peak=False):
    if peak:return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    return int(pathlib.Path("/proc/self/statm").read_text().split()[1])*os.sysconf("SC_PAGE_SIZE")//1024
def timed(fn):
    t=time.monotonic();r=fn();return (time.monotonic()-t)*1000,r
w=m.Notepad()
m.QMessageBox.critical=lambda *a,**k: (_ for _ in ()).throw(RuntimeError(str(a)))
m.QMessageBox.warning=lambda *a,**k: None
m.QMessageBox.information=lambda *a,**k: None
def run():
    row("idle_rss","none",0,rss(),"KiB")
    for fmt in ["utf8","utf16","crlf"]:
        for mib in [1,15]:
            if os.environ.get("BP_BENCH_FORMAT") and (fmt!=os.environ["BP_BENCH_FORMAT"] or mib!=int(os.environ["BP_BENCH_SIZE"])):continue
            path=pathlib.Path(fixture_root)/f"{fmt}_{mib}.txt";data=path.read_bytes()
            t=time.monotonic()
            for _ in range(3): normalized,enc,ending=m.read_text.__globals__["decode_text"](data)
            row("decode",fmt,len(data),(time.monotonic()-t)*1000/3)
            w.unsaved_changes_flag=False;w.textedit.document().setModified(False)
            m.QFileDialog.getOpenFileName=lambda *a,**k:(str(path),"")
            def opening(): w.open_file();app.processEvents()
            dt,_=timed(opening);row("open",fmt,len(data),dt)
            out=pathlib.Path(fixture_root)/"python-output.txt";w.file_path=str(out)
            dt,ok=timed(w.save_file);row("save",fmt,len(data),dt)
            assert ok and out.read_bytes()==data,"roundtrip mismatch"
            start=QtGui.QTextCursor.MoveOperation.Start if binding=="PyQt6" else QtGui.QTextCursor.Start
            w.textedit.moveCursor(start);m.QInputDialog.getText=lambda *a,**k:("needle",True)
            dt,_=timed(w.find_function);row("find",fmt,len(data),dt)
            answers=iter([("needle",True),("thread",True)]);m.QInputDialog.getText=lambda *a,**k:next(answers)
            def replacing():w.replace_function();app.processEvents()
            dt,_=timed(replacing);row("replace_all",fmt,len(data),dt)
            text=w.textedit.toPlainText()
            assert "needle" not in text and text.count("thread")==normalized.count("needle"),"replace mismatch"
            row("loaded_rss",fmt,len(data),rss(),"KiB");row("peak_rss",fmt,len(data),rss(True),"KiB")
            w.unsaved_changes_flag=False;w.textedit.clear();w.textedit.document().setModified(False)
    w.autoSaveTimer.stop();w.cleanupTemp();w.hide();app.quit()
viewport=w.textedit.viewport() # retain the PyQt6 wrapper, not a transient identity
class Watch(QtCore.QObject):
    painted=False
    def eventFilter(self,o,e):
        paint=QtCore.QEvent.Type.Paint if binding=="PyQt6" else QtCore.QEvent.Paint
        if not self.painted and o == viewport and e.type()==paint:
            self.painted=True
            def painted():
                row("startup_first_paint","none",0,time.monotonic()*1000-float(os.environ["BP_BENCH_START_MS"]))
                QtCore.QTimer.singleShot(100,run)
            QtCore.QTimer.singleShot(0,painted)
        return False
watch=Watch();app.installEventFilter(watch);w.show();viewport.update()
getattr(app,"exec" if binding=="PyQt6" else "exec_")()
