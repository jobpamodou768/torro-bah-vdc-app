/* Local canvas adapter for the bundled qrcode-generator library. */
(function (global) {
  "use strict";
  global.QRCode = {
    toCanvas: async function (canvas, value, options) {
      if (!canvas || typeof canvas.getContext !== "function") throw new Error("QR canvas is unavailable");
      if (typeof qrcode !== "function") throw new Error("Bundled QR engine is unavailable");
      const opts = options || {};
      const width = Number(opts.width) || 132;
      const margin = Number.isFinite(opts.margin) ? Math.max(0, opts.margin) : 1;
      const qr = qrcode(0, opts.errorCorrectionLevel || "M");
      qr.addData(String(value));
      qr.make();
      const count = qr.getModuleCount();
      const quiet = margin;
      const total = count + quiet * 2;
      const scale = width / total;
      canvas.width = width;
      canvas.height = width;
      const ctx = canvas.getContext("2d");
      if (!ctx) throw new Error("Unable to create QR canvas context");
      ctx.fillStyle = "#ffffff";
      ctx.fillRect(0, 0, width, width);
      ctx.fillStyle = "#000000";
      for (let row = 0; row < count; row++) {
        for (let col = 0; col < count; col++) {
          if (qr.isDark(row, col)) {
            const x = Math.floor((col + quiet) * scale);
            const y = Math.floor((row + quiet) * scale);
            const right = Math.ceil((col + quiet + 1) * scale);
            const bottom = Math.ceil((row + quiet + 1) * scale);
            ctx.fillRect(x, y, right - x, bottom - y);
          }
        }
      }
      return canvas;
    }
  };
})(window);
