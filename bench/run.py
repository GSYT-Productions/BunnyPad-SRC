#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Linux offscreen benchmark, repeated fresh processes and settings, warm OS cache."""
import argparse,csv,os,pathlib,subprocess,tempfile,time,statistics,json,platform,sys
p=argparse.ArgumentParser();p.add_argument("--runs",type=int,default=3);p.add_argument("--python",default=sys.executable);p.add_argument("--fresh-scenarios",action="store_true");p.add_argument("--output",default="bench/results");a=p.parse_args()
root=pathlib.Path(__file__).resolve().parent.parent
out=root/a.output;out.mkdir(parents=True,exist_ok=True)
with tempfile.TemporaryDirectory(prefix="bp-bench-") as tmp:
    fixtures=pathlib.Path(tmp)/"fixtures";fixtures.mkdir()
    for fmt in ["utf8","utf16","crlf"]:
        for size in [1,15]:
            target=size*1024*1024;ending=b"\r\n" if fmt=="crlf" else b"\n"
            line=b"BunnyPad text benchmark. "+b"x"*102+ending
            count=(target-2)//2 if fmt=="utf16" else target
            buf=bytearray((line*(count//len(line)+1))[:count])
            for offset in range(0,count-256,65536):
                at=buf.find(b"\n",offset)+1
                buf[at:at+6]=b"needle"
            data=b"\xff\xfe"+bytes(buf).decode("ascii").encode("utf-16-le") if fmt=="utf16" else bytes(buf)
            assert len(data)==target
            (fixtures/f"{fmt}_{size}.txt").write_bytes(data)
    variants={
     "cpp-qt5":[str(root/"build-qt5/bunnypad_bench"),str(fixtures)],
     "cpp-qt6":[str(root/"build-qt6/bunnypad_bench"),str(fixtures)],
     "python-qt5":[a.python,str(root/"bench/python_app.py"),"PyQt5",str(fixtures),str(root/"PyQt5/main.py")],
     "python-qt6":[a.python,str(root/"bench/python_app.py"),"PyQt6",str(fixtures),str(root/"PyQt6/main.py")]}
    if (root/"build-legacy-check/bunnypad_bench").exists():
        variants["cpp-legacy-config-qt5"]= [str(root/"build-legacy-check/bunnypad_bench"),str(fixtures)]
    rows=[]
    for i in range(a.runs):
        for variant,command in variants.items():
          for fmt,mib in ([(f,n) for f in ["utf8","utf16","crlf"] for n in [1,15]] if a.fresh_scenarios else [("",0)]):
              home=pathlib.Path(tmp)/f"{variant}-{i}-{fmt}-{mib}";home.mkdir()
              env=os.environ.copy();env.update(HOME=str(home),XDG_CONFIG_HOME=str(home/"config"),XDG_DATA_HOME=str(home/"data"),QT_QPA_PLATFORM="offscreen",QT_STYLE_OVERRIDE="Fusion")
              if fmt:env.update(BP_BENCH_FORMAT=fmt,BP_BENCH_SIZE=str(mib))
              env["BP_BENCH_START_MS"]=str(time.monotonic()*1000)
              r=subprocess.run(command,env=env,capture_output=True,text=True,timeout=240,cwd=root)
              (out/f"{variant}-{i}-{fmt}-{mib}.stderr").write_text(r.stderr)
              if r.returncode:raise RuntimeError(f"{variant} failed {r.returncode}: {r.stderr[-3000:]}")
              parsed=list(csv.reader(r.stdout.splitlines()))
              parsed=[x for x in parsed if len(x)==5 and x[0] in ["startup_first_paint","idle_rss","decode","open","save","save_ui","save_peak_rss","find","replace_all","loaded_rss","peak_rss"]]
              assert len(parsed)==((11 if a.fresh_scenarios else 56) if variant.startswith("cpp-") else (9 if a.fresh_scenarios else 44)),(variant,len(parsed),r.stdout)
              for row in parsed:rows.append([variant,i]+row)
              print(f"{variant} run {i+1} complete",flush=True)
    with (out/"raw.csv").open("w") as f:
        w=csv.writer(f);w.writerow(["variant","run","scenario","format","bytes","value","unit"]);w.writerows(rows)
    keys=sorted(set((r[0],r[2],r[3],r[4],r[6]) for r in rows))
    with (out/"median.csv").open("w") as f:
        w=csv.writer(f);w.writerow(["variant","scenario","format","bytes","median","unit"])
        for v,s,fmt,n,u in keys:w.writerow([v,s,fmt,n,statistics.median(float(r[5]) for r in rows if (r[0],r[2],r[3],r[4],r[6])==(v,s,fmt,n,u)),u])
    versions={"native_qt5":subprocess.check_output(["qmake","-query","QT_VERSION"],text=True).strip(),"native_qt6":subprocess.check_output(["qmake6","-query","QT_VERSION"],text=True).strip(),"python_bindings":subprocess.check_output([a.python,"-c","from PyQt5.QtCore import qVersion as a; from PyQt6.QtCore import qVersion as b; print(a(), b())"],text=True).strip(),"legacy_configuration":"Qt5.15 compatibility configuration only, not a Qt5.6 SDK"}
    (out/"machine.json").write_text(json.dumps(dict(toolkits=versions,platform=platform.platform(),cpu=next((l for l in pathlib.Path("/proc/cpuinfo").read_text().splitlines() if "model name" in l),""),runs=a.runs,cache="warm OS page cache, fresh process and settings " + ("per file scenario" if a.fresh_scenarios else "each run"),display="Qt offscreen / Fusion",python=subprocess.check_output([a.python,"--version"],text=True).strip()),indent=2))
