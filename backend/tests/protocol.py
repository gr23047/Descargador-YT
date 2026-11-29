"""Offline integration test: real Rust process + deterministic downloader double."""
import json
import os
from pathlib import Path
import queue
import subprocess
import tempfile
import threading
import time

BINARY = Path(__file__).resolve().parents[1] / 'target/debug/moonmusic-backend'
with tempfile.TemporaryDirectory(prefix='moonmusic-test-') as root:
    root = Path(root)
    fake = root / 'yt-dlp'
    fake.write_text('''#!/usr/bin/env python3
import os, subprocess, sys, time
if '--version' in sys.argv:
    print('test'); sys.exit(0)
url = sys.argv[-1]
print('TRACK:1/1 - Demo', flush=True)
print('PROGRESS: 42.5%|2MiB/s|00:03', flush=True)
if 'slow' in url:
    child = subprocess.Popen(['sleep', '60'])
    print('CHILD:' + str(child.pid), flush=True)
    time.sleep(60)
if 'failure' in url:
    print('ERROR: simulated download failure', file=sys.stderr)
    sys.exit(1)
print('SAVED:/tmp/demo.mp4', flush=True)
''')
    fake.chmod(0o755)
    env = dict(os.environ, PATH=f'{root}:' + os.environ['PATH'])
    process = subprocess.Popen([str(BINARY)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=env)
    events = queue.Queue()
    def read():
        for line in process.stdout:
            events.put(json.loads(line))
    threading.Thread(target=read, daemon=True).start()
    def send(data):
        process.stdin.write(json.dumps(data) + '\n')
        process.stdin.flush()
    def until(predicate):
        deadline = time.monotonic() + 10
        received = []
        while time.monotonic() < deadline:
            event = events.get(timeout=max(.01, deadline - time.monotonic()))
            received.append(event)
            if predicate(event): return received
        raise AssertionError(received)
    def job(id, url='https://youtu.be/demo', folder=None):
        return dict(command='download', id=id, url=url, folder=str(folder or root/'downloads'), mode='video', format='mp4', quality='1080', playlist=False, skip_existing=True, fragments=4)
    def state(id, value):
        return lambda e: e.get('id') == id and e.get('state') == value
    try:
        assert until(lambda e: e['event'] == 'ready')[-1]['available']
        send(job('first'))
        output = until(state('first', 'completed'))
        assert any(e['event'] == 'progress' and e['percent'] == 42.5 for e in output), output
        assert any(e['event'] == 'saved' for e in output), output
        send(job('bad', url='https://youtube.com.attacker.test/a'))
        assert until(lambda e: e.get('id') == 'bad')[-1]['event'] == 'error'
        send(job('error', url='https://youtu.be/failure'))
        until(state('error', 'failed'))
        send(job('slow', url='https://youtu.be/slow'))
        output = until(lambda e: e.get('message', '').startswith('CHILD:'))
        child_pid = int(output[-1]['message'].split(':')[1])
        send(job('queued'))
        until(state('queued', 'queued'))
        send(dict(command='cancel', id='queued'))
        until(state('queued', 'cancelled'))
        send(dict(command='cancel', id='slow'))
        until(state('slow', 'cancelled'))
        # A killed child can briefly be a zombie while init reaps it.
        stat = Path(f'/proc/{child_pid}/stat')
        assert not stat.exists() or stat.read_text().split()[2] == 'Z'
        send(job('eof', url='https://youtu.be/slow'))
        until(state('eof', 'running'))
        process.stdin.close()
        process.wait(timeout=5)
        assert process.returncode == 0
        print('PASS: protocol, progress, completion, validation, failure, queue cancellation, process-group cancellation, EOF shutdown')
    finally:
        if process.poll() is None:
            process.stdin.close()
            process.wait(timeout=5)
