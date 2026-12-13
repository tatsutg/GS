"""Data Check: the Edit window. Hand-kept fixes for one unit / equip, saved into the files the builds read,
then the matching rebuild runs (same Run log as Run fix):

  Release date      release_dates.json                          -> rebuild unitsv2_detail / equipsv2_detail
  English (JP-only) tools/unitsv2_en_glossary.json / equipsv2_en_glossary.json  -> rebuild unitsv2_en / equipsv2_en
  Subtitles         tools/voice_subs_en.json (menu lines) / voice_subs_battle_en.json (battle lines, heard JP -> fixed JP + EN)
                                                                -> voice_subs_extra.py
Blank boxes are skipped. Nothing is written until Save.
"""
import os, sys
import tkinter as tk
from tkinter import ttk, messagebox

import fixes

CLOCK = {'jp': 'JST', 'gl': 'Pacific'}


class Editor:
    def __init__(self, app, row):
        self.app, self.r, p = app, row, app.p
        self.w = w = tk.Toplevel(app.root)
        w.title('Edit %s %s' % (row['id'], row['name']))
        w.configure(bg=p['bg'])
        w.geometry('900x640')
        w.transient(app.root)
        self.date = tk.StringVar(value=row['date'])
        self.en, self.menu, self.battle = [], [], []   # (jp, StringVar) / (slug, jp lines, [StringVar]) / (heard, fix var, en var)

        outer = ttk.Frame(w, padding=14)
        outer.pack(fill='both', expand=True)
        ttk.Label(outer, text='%s  %s' % (row['id'], row['name']), font=('Segoe UI', 11, 'bold')).pack(anchor='w')
        ttk.Label(outer, text='Blank boxes are skipped. Save writes the files, then runs the rebuild they need.',
                  foreground=p['mut']).pack(anchor='w', pady=(2, 8))
        cv = tk.Canvas(outer, bg=p['bg'], highlightthickness=0)
        sb = ttk.Scrollbar(outer, orient='vertical', command=cv.yview)
        self.f = f = ttk.Frame(cv)
        f.bind('<Configure>', lambda e: cv.configure(scrollregion=cv.bbox('all')))
        cv.create_window((0, 0), window=f, anchor='nw')
        cv.configure(yscrollcommand=sb.set)
        btns = ttk.Frame(outer)
        btns.pack(side='bottom', fill='x', pady=(10, 0))
        ttk.Button(btns, text='Save + rebuild', style='Accent.TButton', command=self.save).pack(side='right')
        ttk.Button(btns, text='Cancel', command=w.destroy).pack(side='right', padx=8)
        sb.pack(side='right', fill='y')
        cv.pack(side='left', fill='both', expand=True)
        w.bind('<MouseWheel>', lambda e: cv.yview_scroll(-e.delta // 120, 'units'))
        self.build()

    def head(self, text, note=''):
        ttk.Label(self.f, text=text, font=('Segoe UI', 10, 'bold')).pack(anchor='w', pady=(12, 2))
        if note:
            ttk.Label(self.f, text=note, foreground=self.app.p['mut']).pack(anchor='w')

    def box(self, label, value='', width=80):
        row = ttk.Frame(self.f)
        row.pack(fill='x', pady=2)
        ttk.Label(row, text=label, width=34, wraplength=250).pack(side='left', anchor='n')
        v = tk.StringVar(value=value)
        ttk.Entry(row, textvariable=v, width=width).pack(side='left', fill='x', expand=True)
        return v

    def build(self):
        r = self.r
        if r['kind'] in ('units', 'equips'):
            self.head('Release date (%s server)' % ('Japan' if r['rk'] == 'jp' else 'Global'),
                      'YYYY-MM-DD, or YYYY-MM-DD HH:MM on the %s clock. Kept in release_dates.json.' % CLOCK[r['rk']])
            row = ttk.Frame(self.f)
            row.pack(fill='x')
            ttk.Entry(row, textvariable=self.date, width=20).pack(side='left')
        if r['en_miss']:
            self.head('English (JP-only text)', 'One box per name or sentence, as the English build looks it up.')
            sys.path.insert(0, fixes.TOOLS)
            from build_unitsv2_en import jsplit
            for field, jp in r['en_miss']:
                parts = jsplit(jp) if 'Detail' in field else [jp.strip()]
                for i, part in enumerate(parts):
                    self.en.append((part, self.box('%s%s: %s' % (field, ' %d' % (i + 1) if len(parts) > 1 else '', part))))
        if r['sub_miss']:
            self.head('Subtitles without English')
            for slug, jp, asr in r['sub_miss']:
                if asr:   # battle line: the JP is speech recognition; fix it if misheard
                    for line in jp:
                        ttk.Label(self.f, text='%s (battle, heard: %s)' % (slug, line), foreground=self.app.p['mut']).pack(anchor='w', pady=(6, 0))
                        self.battle.append((line, self.box('  Japanese (fix if misheard)', line), self.box('  English')))
                else:
                    ttk.Label(self.f, text=slug, foreground=self.app.p['mut']).pack(anchor='w', pady=(6, 0))
                    self.menu.append((slug, jp, [self.box('  ' + line) for line in jp]))
        if r['kind'] == 'quests':
            self.head('Nothing to edit by hand for quests', 'Quest data comes from the game files only: use Run fix.')
        hero = [s for s in r['steps'] if s[0] == 'hero']
        if hero:
            self.head('Protagonist card', 'Missing in modal.js: Run fix adds %s.' % ', '.join('%s: %s' % kv for kv in hero[0][1]))

    def save(self):
        r, steps, done = self.r, [], []
        try:
            d = self.date.get().strip()
            if r['kind'] in ('units', 'equips') and d and d != r['date']:
                fixes.set_date(r['kind'], r['id'], r['rk'], d)
                steps.append(('detail' if r['kind'] == 'units' else 'eqdetail', r['region']))
                done.append('release date %s' % d)
            en = [(jp, v.get().strip()) for jp, v in self.en if v.get().strip()]
            if en:
                fixes.set_gloss(r['kind'], en)
                steps.append(('en_units' if r['kind'] == 'units' else 'en_equips',))
                done.append('%d English lines' % len(en))
            menu = []
            for slug, jp, vs in self.menu:
                got = [v.get().strip() for v in vs]
                if any(got) and not all(got):
                    raise ValueError('%s: fill every line or none (the subtitle timing needs the same line count)' % slug)
                if all(got):
                    menu.append((jp, got))
            battle = [(heard, fx.get().strip(), ev.get().strip()) for heard, fx, ev in self.battle if ev.get().strip()]
            if menu or battle:
                fixes.set_subs(menu, battle)
                steps.append(('subs',))
                done.append('%d subtitle lines' % (len(menu) + len(battle)))
        except ValueError as ex:
            messagebox.showerror('Not saved', str(ex), parent=self.w)
            return
        if not done:
            self.w.destroy()
            return
        self.w.destroy()
        note = 'Saved: ' + ', '.join(done)
        self.app.status.configure(text=note + ' (rebuild not run yet)')
        self.app.run_steps(steps, '%s %s' % (r['id'], r['name']), done_note=note)
