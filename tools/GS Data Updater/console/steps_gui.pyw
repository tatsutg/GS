r"""Window versions of the two update .bat files (same scripts, same order, nothing to install).

  steps_gui.pyw update  ->  "GS Data Updater - 1 Update (Old Window).bat"   (decrypt DBs, sync game files, decrypt Lua)
  steps_gui.pyw build   ->  "GS Data Updater - 2 Build JP + English (Old Window).bat"  (Global + JP builds, JP English)

One row per step, a GL and a JP column, a result column, progress bar, Stop, full log.
A failed script stops the run (nothing after it runs), like the .bat files. Afterwards: commit + push.
Light or dark follows the Windows app theme, read when the window opens.
"""
import ctypes, os, queue, re, subprocess, sys, threading, winreg
import tkinter as tk
from tkinter import ttk, messagebox

TOOLS = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))   # tools\GS Data Updater\console\this file
REPO = os.path.dirname(TOOLS)
# python.exe next to this interpreter (pythonw.exe has no console output to read)
PY = os.path.join(os.path.dirname(sys.executable), 'python.exe')
if not os.path.exists(PY):
    PY = sys.executable

JP = {'GS_REGION': 'Japan'}
# rows: step titles; jobs: (row, column, script, args, extra env) in the order the .bat runs them
CONFIGS = {
    'update': dict(
        title='Update game data (GL + JP)',
        rows=['1. Decrypt databases', '2. Sync game files', '3. Decrypt Lua'],
        jobs=[(0, 'GL', 'decrypt_db.py', ['GL'], {}), (0, 'JP', 'decrypt_db.py', ['JP'], {}),
              # JP first: GL skips files that are the same as in Japan
              (1, 'JP', 'sync_dlc.py', ['JP'], {}), (1, 'GL', 'sync_dlc.py', ['GL'], {}),
              (2, 'GL', 'decrypt_lua.py', ['Global'], 'lua'), (2, 'JP', 'decrypt_lua.py', ['Japan'], 'lua')],
        done='DONE. Check the log, then commit + push. Next: "GS Data Updater - 2 Build JP + English".'),
    'build': dict(
        title='Build JP data + English',
        rows=['1. Units', '2. Equips', '3. Summons', '4. Quests', '5. English units', '6. English equips'],
        # Global first: the JP English names and the JP-only list read the Global build
        jobs=[(0, 'GL', 'build_unitsv2_detail.py', [], {}), (1, 'GL', 'build_equipsv2_detail.py', [], {}),
              (0, 'JP', 'build_unitsv2_detail.py', [], JP), (1, 'JP', 'build_equipsv2_detail.py', [], JP),
              (2, 'JP', 'build_summons_detail.py', [], JP), (3, 'JP', 'build_quests_detail.py', [], JP),
              (4, 'JP', 'build_unitsv2_en.py', [], {}), (5, 'JP', 'build_equipsv2_en.py', [], {})],
        done='DONE. Lines still in Japanese: python tools\\build_unitsv2_en.py --miss (and build_equipsv2_en.py --miss). Then commit + push.'),
}

PROG = re.compile(r'^\[(GL|JP)\] (\d+) / (\d+) files \((\d+)%\)')
TOTALS = [re.compile(r'^\[(?:GL|JP)\] (?:TOTAL  )?same (\d+) / changed (\d+) / new (\d+)'),   # decrypt_db, sync_dlc
          re.compile(r'^(?:Global|Japan) (\d+) written, (\d+) unchanged, (\d+) failed')]       # decrypt_lua

try:
    ctypes.windll.shcore.SetProcessDpiAwareness(2)
except (AttributeError, OSError):
    pass

PAL = {
    'light': dict(bg='#f3f3f3', fg='#1b1b1b', mut='#5f5f5f', field='#ffffff', line='#d0d0d0', head='#ffffff',
                  sel='#cce4f7', btn='#fdfdfd', btnh='#e5f1fb', acc='#0067c0', accfg='#ffffff', trough='#e3e3e3',
                  bad='#c42b1c'),
    'dark': dict(bg='#202020', fg='#f0f0f0', mut='#a0a0a0', field='#2b2b2b', line='#3d3d3d', head='#2b2b2b',
                 sel='#0e3a5c', btn='#2d2d2d', btnh='#3a3a3a', acc='#4cc2ff', accfg='#000000', trough='#3a3a3a',
                 bad='#ff99a4'),
}


def windows_dark():
    try:
        k = winreg.OpenKey(winreg.HKEY_CURRENT_USER, r'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize')
        return winreg.QueryValueEx(k, 'AppsUseLightTheme')[0] == 0
    except OSError:
        return False


def lua_key():
    k = os.environ.get('GS_LUA_KEY', '').strip()
    f = os.path.join(TOOLS, 'lua_key.txt')
    if not k and os.path.exists(f):
        with open(f, encoding='utf-8') as fh:
            k = fh.readline().strip()
    return k


def result_text(line):
    """Short result from a script's summary line ('6 changed, 1 new', '1234 families'), or None."""
    m = TOTALS[0].match(line)
    if m:
        c, n = int(m.group(2)), int(m.group(3))
        return ', '.join(x for x in ('%d changed' % c if c else '', '%d new' % n if n else '') if x) or 'no change'
    m = TOTALS[1].match(line)
    if m:
        w, b = int(m.group(1)), int(m.group(3))
        return ('%d written' % w if w else 'no change') + (', %d FAILED' % b if b else '')
    if ' -> ' in line:                            # build scripts: "1234 families -> path (KB)"
        return line.split(' -> ')[0].split(', {')[0][:40]
    return None


class App:
    def __init__(self, root, cfg):
        self.root, self.cfg, self.q, self.stop = root, cfg, queue.Queue(), threading.Event()
        self.proc = self.worker = None
        self.mode = 'dark' if windows_dark() else 'light'
        self.p = self.style()
        self.build()
        root.protocol('WM_DELETE_WINDOW', self.close)
        root.after(100, self.poll)

    # ---------------------------------------------------------------- look (same as the BlueStacks copy GUI)
    def style(self):
        p, r = PAL[self.mode], self.root
        st = ttk.Style(r)
        st.theme_use('clam')
        r.configure(bg=p['bg'])
        st.configure('.', background=p['bg'], foreground=p['fg'], fieldbackground=p['field'], bordercolor=p['line'],
                     lightcolor=p['bg'], darkcolor=p['bg'], troughcolor=p['trough'], font=('Segoe UI', 9))
        st.configure('TButton', background=p['btn'], bordercolor=p['line'], padding=(12, 4), focuscolor=p['bg'])
        st.map('TButton', background=[('disabled', p['bg']), ('active', p['btnh'])], foreground=[('disabled', p['mut'])])
        st.configure('Accent.TButton', background=p['acc'], foreground=p['accfg'], bordercolor=p['acc'])
        st.map('Accent.TButton', background=[('disabled', p['trough']), ('active', p['acc'])], foreground=[('disabled', p['mut'])])
        st.configure('Treeview', background=p['field'], fieldbackground=p['field'], foreground=p['fg'], bordercolor=p['line'], rowheight=24)
        st.configure('Treeview.Heading', background=p['head'], foreground=p['mut'], bordercolor=p['line'], relief='flat')
        st.map('Treeview', background=[('selected', p['sel'])], foreground=[('selected', p['fg'])])
        st.configure('Horizontal.TProgressbar', background=p['acc'], lightcolor=p['acc'], darkcolor=p['acc'], bordercolor=p['trough'], thickness=12)
        if self.mode == 'dark':   # dark title bar (Windows 10 2004+ / 11); harmless where unsupported
            try:
                r.update()
                hwnd = ctypes.windll.user32.GetParent(r.winfo_id())
                ctypes.windll.dwmapi.DwmSetWindowAttribute(hwnd, 20, ctypes.byref(ctypes.c_int(1)), 4)
            except (AttributeError, OSError):
                pass
        return p

    def build(self):
        p, cfg = self.p, self.cfg
        f = ttk.Frame(self.root, padding=14)
        f.pack(fill='both', expand=True)
        top = ttk.Frame(f)
        top.pack(fill='x')
        ttk.Label(top, text=cfg['title'], font=('Segoe UI', 11, 'bold')).pack(side='left')
        ttk.Label(top, text='Theme: auto (%s)' % self.mode, foreground=p['mut']).pack(side='right')
        self.tv = ttk.Treeview(f, columns=('step', 'GL', 'JP', 'res'), show='headings', height=len(cfg['rows']), selectmode='none')
        for c, w, t in (('step', 200, 'Step'), ('GL', 90, 'GL'), ('JP', 90, 'JP'), ('res', 320, 'Result')):
            self.tv.heading(c, text=t, anchor='w')
            self.tv.column(c, width=w, anchor='w', stretch=(c == 'res'))
        self.tv.tag_configure('done', foreground=p['mut'])
        self.tv.tag_configure('run', foreground=p['acc'])
        self.tv.tag_configure('bad', foreground=p['bad'])
        self.rows = [self.tv.insert('', 'end') for _ in cfg['rows']]
        self.reset_rows('')
        self.tv.pack(fill='x', pady=(8, 10))
        row = ttk.Frame(f)
        row.pack(fill='x')
        self.b_run = ttk.Button(row, text='Run all', style='Accent.TButton', command=self.start)
        self.b_run.pack(side='left')
        self.b_stop = ttk.Button(row, text='Stop', command=self.do_stop, state='disabled')
        self.b_stop.pack(side='left', padx=6)
        ttk.Button(row, text='Open repo folder', command=lambda: os.startfile(REPO)).pack(side='right')
        note = ''
        if any(j[4] == 'lua' for j in cfg['jobs']):
            note = '  ·  ' + ('Lua key found' if lua_key() else 'NO Lua key: Decrypt Lua will be skipped (put it in tools\\lua_key.txt)')
        self.status = ttk.Label(f, text='Ready. Repo: %s%s' % (REPO, note))
        self.status.pack(anchor='w', pady=(12, 4))
        self.pb = ttk.Progressbar(f, length=680, maximum=1)
        self.pb.pack(fill='x')
        self.log = tk.Text(f, height=14, font=('Consolas', 9), relief='flat', bd=0, bg=p['field'], fg=p['fg'],
                           insertbackground=p['fg'], highlightthickness=1, highlightbackground=p['line'],
                           padx=8, pady=6, wrap='none', state='disabled')
        self.log.pack(fill='both', expand=True, pady=(10, 0))

    def reset_rows(self, wait):
        for i, t in enumerate(self.cfg['rows']):
            cols = {c for r, c, *_ in self.cfg['jobs'] if r == i}
            self.tv.item(self.rows[i], values=('    ' + t, wait if 'GL' in cols else '—', wait if 'JP' in cols else '—', ''), tags=())

    # ---------------------------------------------------------------- run (background thread)
    def start(self):
        self.stop.clear()
        self.reset_rows('waiting')
        self.on_log('', clear=True)
        self.b_run.configure(state='disabled')
        self.b_stop.configure(state='normal')
        self.worker = threading.Thread(target=self.run, daemon=True)
        self.worker.start()

    def run(self):
        base = dict(os.environ, PYTHONUTF8='1', PYTHONIOENCODING='utf-8')
        base.pop('GS_REGION', None)
        key = lua_key()
        rows, jobs = self.cfg['rows'], self.cfg['jobs']
        left = [sum(1 for j in jobs if j[0] == i) for i in range(len(rows))]
        results = [[] for _ in rows]
        failed = False
        for n, (ri, col, script, args, extra) in enumerate(jobs):
            if self.stop.is_set():
                break
            title = rows[ri]
            self.q.put(('row', (ri, 'run', '▶  ' + title, None)))
            self.q.put(('log', '===== %s %s =====\n' % (col, title.split('. ', 1)[-1])))
            if extra == 'lua' and not key:
                ok, res = True, 'skipped (no Lua key)'
                self.q.put(('cell', (ri, col, 'skipped')))
            else:
                env = dict(base, **(dict(GS_LUA_KEY=key) if extra == 'lua' else extra))
                self.q.put(('cell', (ri, col, 'running')))
                self.q.put(('prog', (n, len(jobs), 'Job %d of %d · %s · %s' % (n + 1, len(jobs), title.split('. ', 1)[-1], col))))
                res, code = self.run_script(script, args, ri, col, env, n, len(jobs))
                ok = code == 0
                self.q.put(('cell', (ri, col, 'done' if ok else ('stopped' if self.stop.is_set() else 'FAILED'))))
            results[ri].append('%s %s' % (col, res or ('done' if ok else 'failed')))
            left[ri] -= 1
            self.q.put(('prog', (n + 1, len(jobs), None)))
            if not ok:
                failed = True
                self.q.put(('row', (ri, 'bad', '✗  ' + title, ' · '.join(results[ri]))))
                break
            self.q.put(('row', (ri, 'done' if not left[ri] else 'run', ('✓  ' if not left[ri] else '▶  ') + title,
                                ' · '.join(results[ri]))))
            self.q.put(('log', '\n'))
        self.q.put(('done', 'stopped' if self.stop.is_set() else 'failed' if failed else 'ok'))

    def run_script(self, script, args, ri, col, env, n, jobs):
        """Run one script; stream its output to the log; return (result text, exit code)."""
        self.proc = subprocess.Popen([PY, '-u', os.path.join(TOOLS, script)] + args, cwd=REPO, env=env,
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                     encoding='utf-8', errors='replace', creationflags=subprocess.CREATE_NO_WINDOW)
        res = None
        for line in self.proc.stdout:            # text mode splits on \r too, so progress redraws arrive as lines
            line = line.rstrip('\n')
            if not line.strip():                 # blanks left by the \r redraws
                continue
            m = PROG.match(line)
            if m:
                i, t, pc = int(m.group(2)), int(m.group(3)), int(m.group(4))
                self.q.put(('prog', (n + i / max(t, 1), jobs, '%s · %s  %s / %s files (%d%%)'
                                     % (self.cfg['rows'][ri].split('. ', 1)[-1], col, format(i, ','), format(t, ','), pc))))
                self.q.put(('cell', (ri, col, '%d%%' % pc)))
                continue
            res = result_text(line) or res
            self.q.put(('log', line + '\n'))
        code = self.proc.wait()
        self.proc = None
        return res, code

    def do_stop(self):
        self.stop.set()
        if self.proc:
            self.proc.terminate()

    # ---------------------------------------------------------------- UI updates (main thread only)
    def poll(self):
        try:
            while True:
                kind, val = self.q.get_nowait()
                getattr(self, 'on_' + kind)(val)
        except queue.Empty:
            pass
        self.root.after(100, self.poll)

    def on_cell(self, val):
        ri, col, text = val
        self.tv.set(self.rows[ri], col, text)

    def on_row(self, val):
        ri, tag, title, res = val
        iid = self.rows[ri]
        self.tv.item(iid, tags=(tag,))
        self.tv.set(iid, 'step', title)
        if res is not None:
            self.tv.set(iid, 'res', res)

    def on_log(self, s, clear=False):
        self.log.configure(state='normal')
        if clear:
            self.log.delete('1.0', 'end')
        self.log.insert('end', s)
        self.log.see('end')
        self.log.configure(state='disabled')

    def on_prog(self, val):
        x, t, text = val
        self.pb.configure(maximum=t, value=x)
        if text:
            self.status.configure(text=text)

    def on_done(self, how):
        self.worker = None
        self.b_run.configure(state='normal')
        self.b_stop.configure(state='disabled')
        self.status.configure(text={'ok': self.cfg['done'],
                                    'failed': 'FAILED - see the error in the log. Nothing after it was run.',
                                    'stopped': 'Stopped. Files written so far are kept.'}[how])

    def close(self):
        if self.worker and not messagebox.askyesno('Still running', 'Stop the running step and close?'):
            return
        self.do_stop()
        self.root.destroy()


if __name__ == '__main__':
    which = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] in CONFIGS else 'update'
    root = tk.Tk()
    root.title('GS ' + CONFIGS[which]['title'])
    root.minsize(760, 480)
    App(root, CONFIGS[which])
    root.mainloop()
