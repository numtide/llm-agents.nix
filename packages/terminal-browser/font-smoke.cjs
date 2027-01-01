// Renders a form control, which crashes Chromium in Skia when fontconfig has
// no configuration.
const { app, BrowserWindow } = require("electron");

app.whenReady().then(async () => {
  const win = new BrowserWindow({ show: false });
  win.webContents.on("render-process-gone", (_event, details) => {
    console.error(`renderer gone: ${details.reason}`);
    app.exit(1);
  });
  try {
    await win.loadURL("data:text/html,<input value=a>");
    // Forces a layout, and with it the font lookup, without needing a frame.
    await win.webContents.executeJavaScript("document.body.offsetWidth");
    app.exit(0);
  } catch (error) {
    console.error(error);
    app.exit(1);
  }
});
