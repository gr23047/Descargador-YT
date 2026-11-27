import tkinter as tk
from tkinter import ttk, filedialog, messagebox
import threading, queue, subprocess, signal, os, sys, shutil, re
from pathlib import Path
from urllib.parse import urlsplit

def command(url, folder, fmt, quality, skip):
    args = [sys.executable, '-m', 'yt_dlp', '--ignore-config', '--yes-playlist', '--newline', '--progress', '--no-simulate', '--no-colors', '--continue', '--no-overwrites', '-f', 'bestaudio/best', '-x', '--audio-format', fmt, '--audio-quality', quality, '--embed-metadata', '-P', folder, '-o', '%(playlist_title|Singles)s/%(playlist_index|0)03d - %(title).150B [%(id)s].%(ext)s', '--progress-template', 'download:PROGRESS:%(progress._percent_str)s', '--print', 'before_dl:TRACK:%(playlist_index|1)s/%(n_entries|?)s - %(title)s', '--print', 'after_move:SAVED:%(filepath)s']
    if skip: args += ['--download-archive', str(Path(folder)/'.moonmusic-archive.txt')]
    return args + ['--', url]

class App:
    def __init__(self, root):
        self.root=root; self.events=queue.Queue(); self.proc=None; self.running=False; self.cancel=threading.Event(); self.lock=threading.Lock()
        root.title('MoonMusic • Playlist Downloader'); root.geometry('790x650'); root.minsize(600,550); root.configure(bg='#111827')
        style=ttk.Style(); style.theme_use('clam'); style.configure('TFrame',background='#111827'); style.configure('TLabel',background='#111827',foreground='#e5e7eb',font=('Sans',11)); style.configure('TCheckbutton',background='#111827',foreground='#e5e7eb'); style.configure('TButton',padding=8); style.configure('Accent.TButton',background='#2563eb',foreground='white',font=('Sans',11,'bold')); style.map('Accent.TButton',background=[('active','#1d4ed8')]); style.configure('Horizontal.TProgressbar',background='#38bdf8',troughcolor='#273449')
        body=ttk.Frame(root,padding=24); body.pack(fill='both',expand=True); body.columnconfigure(0,weight=1); body.rowconfigure(10,weight=1)
        ttk.Label(body,text='♫  MoonMusic',font=('Sans',25,'bold'),foreground='#60a5fa').grid(row=0,column=0,sticky='w'); ttk.Label(body,text='Tu música, una playlist a la vez.').grid(row=1,column=0,sticky='w',pady=(0,20))
        self.url=tk.StringVar(); self.folder=tk.StringVar(value=str(Path.home()/'Music'/'MoonMusic')); self.fmt=tk.StringVar(value='mp3'); self.quality=tk.StringVar(value='192K'); self.skip=tk.BooleanVar(value=True)
        ttk.Label(body,text='Enlace de la playlist o canción').grid(row=2,column=0,sticky='w'); ttk.Entry(body,textvariable=self.url).grid(row=3,column=0,sticky='ew',pady=(5,12),ipady=5)
        ttk.Label(body,text='Carpeta de destino').grid(row=4,column=0,sticky='w'); path=ttk.Frame(body); path.grid(row=5,column=0,sticky='ew',pady=(5,12)); path.columnconfigure(0,weight=1); ttk.Entry(path,textvariable=self.folder).grid(row=0,column=0,sticky='ew',ipady=4); ttk.Button(path,text='Elegir…',command=self.choose).grid(row=0,column=1,padx=(8,0)); ttk.Button(path,text='Abrir',command=self.open_folder).grid(row=0,column=2,padx=(8,0))
        opts=ttk.Frame(body); opts.grid(row=6,column=0,sticky='ew'); ttk.Label(opts,text='Formato').pack(side='left'); ttk.Combobox(opts,textvariable=self.fmt,values=['mp3','m4a','opus','flac'],state='readonly',width=7).pack(side='left',padx=8); ttk.Label(opts,text='Calidad').pack(side='left'); ttk.Combobox(opts,textvariable=self.quality,values=['128K','192K','256K','320K','0'],state='readonly',width=7).pack(side='left',padx=8); ttk.Checkbutton(opts,text='Evitar duplicados',variable=self.skip).pack(side='left',padx=5)
        buttons=ttk.Frame(body); buttons.grid(row=7,column=0,sticky='ew',pady=15); self.startbtn=ttk.Button(buttons,text='Descargar playlist',style='Accent.TButton',command=self.start); self.startbtn.pack(side='left'); self.stopbtn=ttk.Button(buttons,text='Cancelar',command=self.stop,state='disabled'); self.stopbtn.pack(side='left',padx=8)
        self.status=tk.StringVar(value='Listo para descargar'); ttk.Label(body,textvariable=self.status,wraplength=680).grid(row=8,column=0,sticky='w'); self.bar=ttk.Progressbar(body,maximum=100); self.bar.grid(row=9,column=0,sticky='ew',pady=8)
        self.log=tk.Text(body,bg='#0b1220',fg='#cbd5e1',insertbackground='white',font=('Monospace',10),height=8,wrap='word',relief='flat',state='disabled'); self.log.grid(row=10,column=0,sticky='nsew'); ttk.Label(body,text='Usa únicamente contenido que tengas autorización para descargar.',font=('Sans',9)).grid(row=11,column=0,sticky='w',pady=(10,0)); root.protocol('WM_DELETE_WINDOW',self.close); root.after(100,self.poll)
    def choose(self):
        p=filedialog.askdirectory();
        if p: self.folder.set(p)
    def open_folder(self):
        try:
            p=Path(self.folder.get()).expanduser(); p.mkdir(parents=True,exist_ok=True); subprocess.Popen(['xdg-open',str(p)])
        except OSError as e: messagebox.showerror('Error',str(e))
    def start(self):
        if self.running: return
        url=self.url.get().strip()
        try: valid=urlsplit(url).scheme in ('http','https') and bool(urlsplit(url).hostname)
        except ValueError: valid=False
        if not valid: return messagebox.showerror('Enlace inválido','Introduce una URL http o https.')
        if not self.folder.get().strip(): return messagebox.showerror('Carpeta','Elige una carpeta.')
        if not shutil.which('ffmpeg') or not shutil.which('ffprobe'): return messagebox.showerror('Dependencias','Instala ffmpeg y ffprobe.')
        try:
            import yt_dlp
            folder=Path(self.folder.get()).expanduser().resolve(); folder.mkdir(parents=True,exist_ok=True)
        except (ImportError,OSError) as e: return messagebox.showerror('Error',str(e))
        self.running=True; self.cancel.clear(); self.startbtn.configure(state='disabled'); self.stopbtn.configure(state='normal'); self.bar['value']=0; self.status.set('Preparando playlist…'); self.log.configure(state='normal'); self.log.delete('1.0','end'); self.log.configure(state='disabled'); threading.Thread(target=self.worker,args=(command(url,str(folder),self.fmt.get(),self.quality.get(),self.skip.get()),),daemon=True).start()
    def worker(self,args):
        count=0; code=-1
        try:
            with self.lock:
                if self.cancel.is_set(): return
                self.proc=subprocess.Popen(args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,encoding='utf-8',errors='replace',start_new_session=True,bufsize=1)
            for line in self.proc.stdout:
                line=line.strip()
                if line.startswith('PROGRESS:'):
                    m=re.search(r'([\d.]+)%',line)
                    if m: self.events.put(('progress',float(m.group(1))))
                elif line.startswith('TRACK:'): self.events.put(('track',line[6:]))
                else:
                    if line.startswith('SAVED:'): count+=1
                    self.events.put(('log',line))
            code=self.proc.wait()
        except Exception as e: self.events.put(('log',str(e)))
        finally:
            with self.lock: self.proc=None
            self.events.put(('done',(code,count,self.cancel.is_set())))
    def stop(self):
        self.cancel.set(); self.status.set('Cancelando…'); self.stopbtn.configure(state='disabled')
        with self.lock:
            if self.proc and self.proc.poll() is None:
                try: os.killpg(self.proc.pid,signal.SIGTERM)
                except ProcessLookupError: pass
    def poll(self):
        try:
            while True:
                kind,value=self.events.get_nowait()
                if kind=='progress': self.bar['value']=value
                elif kind=='track': self.status.set(value); self.bar['value']=0
                elif kind=='log': self.log.configure(state='normal'); self.log.insert('end',value+'\n'); self.log.see('end'); self.log.configure(state='disabled')
                elif kind=='done':
                    code,count,cancelled=value; self.running=False; self.startbtn.configure(state='normal'); self.stopbtn.configure(state='disabled'); self.status.set(f'Cancelado · {count} archivos nuevos' if cancelled else f'Finalizado · {count} archivos nuevos' if code==0 else f'Finalizado con errores · {count} archivos nuevos. Revisa el registro.');
                    if code==0 and not cancelled: self.bar['value']=100
        except queue.Empty: pass
        self.root.after(100,self.poll)
    def close(self):
        if self.running:
            if not messagebox.askyesno('Salir','¿Cancelar la descarga y salir?'): return
            self.stop()
        self.root.destroy()

if __name__=='__main__':
    root=tk.Tk(); App(root); root.mainloop()
