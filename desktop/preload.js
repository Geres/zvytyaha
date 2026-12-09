const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('zvDesktop', {
  quit: () => ipcRenderer.send('zv-quit'),
  fullscreen: () => ipcRenderer.send('zv-fullscreen')
});
