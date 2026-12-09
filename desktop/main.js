// Звитяга — настільна версія для Steam Deck і Linux.
// Завантажує онлайн-версію гри (вона оновлюється сама), а без інтернету — вбудовану копію.
const { app, BrowserWindow, Menu, ipcMain } = require('electron');
const path = require('path');

app.commandLine.appendSwitch('no-sandbox');
app.commandLine.appendSwitch('enable-gpu-rasterization');
app.commandLine.appendSwitch('ignore-gpu-blocklist');

const URL = 'https://geres.github.io/zvytyaha/';
let win, offline = false;

function loadOffline() {
  if (offline) return;
  offline = true;
  win.loadFile(path.join(__dirname, 'app', 'index.html'));
}

function create() {
  Menu.setApplicationMenu(null);
  win = new BrowserWindow({
    width: 1280, height: 800, fullscreen: true, autoHideMenuBar: true,
    backgroundColor: '#e8efe0', title: 'Звитяга',
    icon: path.join(__dirname, 'app', 'icon.png'),
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, sandbox: false }
  });
  win.webContents.on('did-fail-load', (e, code, desc, url, isMain) => { if (isMain) loadOffline(); });
  win.webContents.on('before-input-event', (e, i) => {
    if (i.type !== 'keyDown') return;
    if (i.key === 'F11') { win.setFullScreen(!win.isFullScreen()); e.preventDefault(); }
    if (i.control && i.key.toLowerCase() === 'q') app.quit();
    if (i.key === 'F5') { offline = false; win.loadURL(URL); }
  });
  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  win.loadURL(URL).catch(loadOffline);
}

ipcMain.on('zv-quit', () => app.quit());
ipcMain.on('zv-fullscreen', () => win && win.setFullScreen(!win.isFullScreen()));
app.whenReady().then(create);
app.on('window-all-closed', () => app.quit());
