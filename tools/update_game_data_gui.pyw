r"""Window version of "(1) Update game data - decrypt + sync.bat" (same steps, same scripts, nothing to install).

Double-click "(1) Update game data - GUI.bat" or this file.
Runs, in order (one row per step, GL / JP columns):
  1. tools\decrypt_db.py   GL, JP       master DBs -> dlc\<Region>\_DATABASE
  2. tools\sync_dlc.py     JP, GL       game files -> dlc\<Region> (JP first: GL skips files same as Japan)
  3. tools\decrypt_lua.py  Global, Japan  -> dlc\<Region>\additional_lua (key: GS_LUA_KEY, else tools\lua_key.txt)
Each run's full output goes to the log box. Stop ends the running script. Afterwards: commit + push.
Light or dark follows the Windows app theme, read when the window opens.
"""
import ctypes, os, queue, re, subprocess, sys, threading, time, winreg
import tkinter as tk
from tkinter import ttk, messagebox

TOOLS = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(TOOLS)
# python.exe next to this interpreter (pythonw.exe has no console output to read)
PY = os.path.join(os.path.dirname(sys.executable), 'python.exe')
if not os.path.exists(PY):
    PY = sys.executable

# (row title, script, [(column, argument), ...]) in the order the .bat runs them
STEPS = [
    ('1. Decrypt databases', 'decrypt_db.py', [('GL', 'GL'), ('JP', 'JP')]),
    ('2. Sync game files', 'sync_dlc.py', [('JP', 'JP'), ('GL', 'GL')]),
    ('3. Decrypt Lua', 'decrypt_lua.py', [('GL', 'Global'), ('JP', 'Japan')]),
]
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
    """'6 changed, 1 new' from a script's summary line, or None."""
    m = TOTALS[0].match(line)
    if m:
        c, n = int(m.group(2)), int(m.group(3))
        return ', '.join(x for x in ('%d changed' % c if c else '', '%d new' % n if n else '') if x) or 'no change'
    m = TOTALS[1].match(line)
    if m:
        w, b = int(m.group(1)), int(m.group(3))
        return ('%d written' % w if w else 'no change') + (', %d FAILED' % b if b else '')
    return None


class App:
    def __init__(self, root):
        self.root, self.q, self.stop = root, queue.Queue(), threading.Event()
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
        p = self.p
        f = ttk.Frame(self.root, padding=14)
        f.pack(fill='both', expand=True)
        top = ttk.Frame(f)
        top.pack(fill='x')
        ttk.Label(top, text='Update game data (GL + JP)', font=('Segoe UI', 11, 'bold')).pack(side='left')
        ttk.Label(top, text='Theme: auto (%s)' % self.mode, foreground=p['mut']).pack(side='right')
        self.tv = ttk.Treeview(f, columns=('step', 'GL', 'JP', 'res'), show='headings', height=3, selectmode='none')
        for c, w, t in (('step', 200, 'Step'), ('GL', 90, 'GL'), ('JP', 90, 'JP'), ('res', 320, 'Result')):
            self.tv.heading(c, text=t, anchor='w')
            self.tv.column(c, width=w, anchor='w', stretch=(c == 'res'))
        self.tv.tag_configure('done', foreground=p['mut'])
        self.tv.tag_configure('run', foreground=p['acc'])
        self.tv.tag_configure('bad', foreground=p['bad'])
        self.rows = [self.tv.insert('', 'end', values=('    ' + t, '', '', '')) for t, _, _ in STEPS]
        self.tv.pack(fill='x', pady=(8, 10))
        row = ttk.Frame(f)
        row.pack(fill='x')
        self.b_run = ttk.Button(row, text='Run all', style='Accent.TButton', command=self.start)
        self.b_run.pack(side='left')
        self.b_stop = ttk.Button(row, text='Stop', command=self.do_stop, state='disabled')
        self.b_stop.pack(side='left', padx=6)
        ttk.Button(row, text='Open repo folder', command=lambda: os.startfile(REPO)).pack(side='right')
        k = 'key found' if lua_key() else 'NO Lua key: step 3 will be skipped (put it in tools\\lua_key.txt)'
        self.status = ttk.Label(f, text='Ready. Repo: %s  ·  %s' % (REPO, k))
        self.status.pack(anchor='w', pady=(12, 4))
        self.pb = ttk.Progressbar(f, length=680, maximum=1)
        self.pb.pack(fill='x')
        self.log = tk.Text(f, height=14, font=('Consolas', 9), relief='flat', bd=0, bg=p['field'], fg=p['fg'],
                           insertbackground=p['fg'], highlightthickness=1, highlightbackground=p['line'],
                           padx=8, pady=6, wrap='none', state='disabled')
        self.log.pack(fill='both', expand=True, pady=(10, 0))

    # ---------------------------------------------------------------- run (background thread)
    def start(self):
        self.stop.clear()
        for i, (t, _, _) in enumerate(STEPS):
            self.tv.item(self.rows[i], values=('    ' + t, 'waiting', 'waiting', ''), tags=())
        self.on_log('', clear=True)
        self.b_run.configure(state='disabled')
        self.b_stop.configure(state='normal')
        self.worker = threading.Thread(target=self.run, daemon=True)
        self.worker.start()

    def run(self):
        env = dict(os.environ, PYTHONUTF8='1', PYTHONIOENCODING='utf-8')
        key = lua_key()
        jobs = sum(len(a) for _, _, a in STEPS)
        n, failed = 0, False
        for si, (title, script, args) in enumerate(STEPS):
            self.q.put(('cell', (si, None, 'run', '▶  ' + title)))
            self.q.put(('log', '===== %s =====\n' % title[3:]))
            results = []
            for col, arg in args:
                if self.stop.is_set():
                    break
                if script == 'decrypt_lua.py' and not key:
                    self.q.put(('cell', (si, col, 'skipped', None)))
                    results.append('%s skipped (no Lua key)' % col)
                    continue
                self.q.put(('cell', (si, col, 'running', None)))
                res, code = self.run_script(script, arg, col, env if script != 'decrypt_lua.py' else dict(env, GS_LUA_KEY=key),
                                            n, jobs)
                ok = code == 0
                failed |= not ok
                self.q.put(('cell', (si, col, 'done' if ok else ('stopped' if self.stop.is_set() else 'FAILED'), None)))
                results.append('%s %s' % (col, res or ('done' if ok else 'failed')))
                n += 1
                self.q.put(('prog', (n, jobs, None)))
                if not ok:
                    break
            self.q.put(('row', (si, ' · '.join(results), 'bad' if failed else 'done', ('✓  ' if not failed else '✗  ') + title)))
            self.q.put(('log', '\n'))
            if failed or self.stop.is_set():
                break
        self.q.put(('done', 'stopped' if self.stop.is_set() else 'failed' if failed else 'ok'))

    def run_script(self, script, arg, col, env, n, jobs):
        """Run one script for one region; stream its output; return (result text, exit code)."""
        self.proc = subprocess.Popen([PY, '-u', os.path.join(TOOLS, script), arg], cwd=REPO, env=env,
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
                                     % (self.cur_title(script), col, format(i, ','), format(t, ','), pc))))
                self.q.put(('cell', (self.step_of(script), col, '%d%%' % pc, None)))
                continue
            res = result_text(line) or res
            self.q.put(('log', line + '\n'))
        code = self.proc.wait()
        self.proc = None
        return res, code

    @staticmethod
    def step_of(script):
        return [s for _, s, _ in STEPS].index(script)

    def cur_title(self, script):
        return STEPS[self.step_of(script)][0][3:]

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
        si, col, text, title = val
        iid = self.rows[si]
        if col:
            self.tv.set(iid, col, text)
        if title:
            self.tv.set(iid, 'step', title)
            self.tv.item(iid, tags=(text,))
            self.status.configure(text='Step %d of %d · %s' % (si + 1, len(STEPS), title[3:].split('. ', 1)[-1]))

    def on_row(self, val):
        si, res, tag, title = val
        self.tv.item(self.rows[si], tags=(tag,))
        self.tv.set(self.rows[si], 'res', res)
        self.tv.set(self.rows[si], 'step', title)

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
        self.status.configure(text={'ok': 'DONE. Check the log, then commit + push. For JP English run "(2) Build JP data + English.bat".',
                                    'failed': 'FAILED - see the error in the log. Nothing after it was run.',
                                    'stopped': 'Stopped. Files written so far are kept.'}[how])

    def close(self):
        if self.worker and not messagebox.askyesno('Still running', 'Stop the running step and close?'):
            return
        self.do_stop()
        self.root.destroy()


if __name__ == '__main__':
    root = tk.Tk()
    root.title('GS Update game data')
    root.minsize(760, 480)
    App(root)
    root.mainloop()
