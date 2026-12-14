/* БИХОН Журнал — версияи компютер (Windows). Ҳамон барномаи телефон. */
const { app, BrowserWindow, shell, Menu, session } = require('electron');
const path = require('path');
if (!app.requestSingleInstanceLock()) { app.quit(); }
let win = null;
function createWindow() {
  win = new BrowserWindow({
    width: 1280, height: 860, minWidth: 380, minHeight: 560,
    title: 'БИХОН Журнал', backgroundColor: '#F2FAFE', show: false,
    icon: path.join(__dirname, 'app', 'icon.png'), autoHideMenuBar: true,
    webPreferences: { contextIsolation: true, nodeIntegration: false, spellcheck: false, webSecurity: false }
  });
  Menu.setApplicationMenu(null);
  win.loadFile(path.join(__dirname, 'app', 'index.html'));
  win.once('ready-to-show', () => { win.maximize(); win.show(); });
  // WhatsApp ва сомонаҳо дар браузери компютер кушода мешаванд
  win.webContents.setWindowOpenHandler(({ url }) => { if (/^https?:/.test(url)) shell.openExternal(url); return { action: 'deny' }; });
  win.webContents.on('will-navigate', (e, url) => { if (!url.startsWith('file:')) { e.preventDefault(); shell.openExternal(url); } });
  win.webContents.on('before-input-event', (e, i) => {
    if (i.type !== 'keyDown') return;
    if (i.key === 'F5') win.webContents.reload();
    if (i.key === 'F11') win.setFullScreen(!win.isFullScreen());
    if (i.control && (i.key === '=' || i.key === '+')) win.webContents.setZoomLevel(win.webContents.getZoomLevel() + 0.5);
    if (i.control && i.key === '-') win.webContents.setZoomLevel(win.webContents.getZoomLevel() - 0.5);
    if (i.control && i.key === '0') win.webContents.setZoomLevel(0);
  });
}
app.whenReady().then(() => {
  session.defaultSession.on('will-download', (event, item) => {
    const file = path.join(app.getPath('downloads'), item.getFilename());
    item.setSavePath(file);
    item.once('done', (e, state) => { if (state === 'completed') shell.showItemInFolder(file); });
  });
  createWindow();
});
app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
app.on('window-all-closed', () => { app.quit(); });
