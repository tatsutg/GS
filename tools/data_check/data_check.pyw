"""GS Data Check app: starts server.py on a free local port and shows web/ in an Edge app window.
The server stops when that window closes. Started by "GS Data Check.exe" (pythonw, no console).
Dev: python -I -X utf8 tools/data_check/server.py 8790, then open the printed URL."""
import os
import subprocess
import sys
import webbrowser

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import server

EDGE = [os.path.join(os.environ.get(v, ''), r'Microsoft\Edge\Application\msedge.exe')
        for v in ('ProgramFiles(x86)', 'ProgramFiles', 'LOCALAPPDATA')]


def main():
    srv, url = server.start()
    edge = next((p for p in EDGE if os.path.isfile(p)), None)
    if not edge:   # no Edge: the default browser, server stays up until this process is ended
        webbrowser.open(url)
        import time
        while True:
            time.sleep(3600)
    # own profile dir = own Edge process, so wait() returns when this window closes
    prof = os.path.join(os.environ.get('LOCALAPPDATA', os.path.expanduser('~')), 'GSDataCheck', 'edge')
    subprocess.call([edge, '--app=' + url, '--user-data-dir=' + prof, '--no-first-run', '--no-default-browser-check',
                     '--window-size=1440,900'])
    srv.shutdown()


if __name__ == '__main__':
    main()
