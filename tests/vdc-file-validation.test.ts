import { readBoundedRequestBody, validateVdcFile } from "../supabase/functions/_shared/vdc-file-validation.ts";

function crc32(bytes: Uint8Array): number {
  let crc = 0xffffffff;
  for (const byte of bytes) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit++) crc = (crc >>> 1) ^ ((crc & 1) ? 0xedb88320 : 0);
  }
  return (crc ^ 0xffffffff) >>> 0;
}
function u32(value: number): Uint8Array {
  return new Uint8Array([(value >>> 24) & 255, (value >>> 16) & 255, (value >>> 8) & 255, value & 255]);
}
function chunk(type: string, data: Uint8Array): Uint8Array {
  const name = new TextEncoder().encode(type);
  const body = new Uint8Array(name.length + data.length);
  body.set(name); body.set(data, name.length);
  return new Uint8Array([...u32(data.length), ...body, ...u32(crc32(body))]);
}
function minimalPng(): Uint8Array {
  const signature = new Uint8Array([137,80,78,71,13,10,26,10]);
  const ihdr = new Uint8Array([0,0,0,1,0,0,0,1,8,6,0,0,0]);
  const idat = new Uint8Array([1,2,3,4]);
  return new Uint8Array([...signature, ...chunk("IHDR", ihdr), ...chunk("IDAT", idat), ...chunk("IEND", new Uint8Array())]);
}
function animatedWebp(): Uint8Array {
  const bytes = new Uint8Array(30);
  bytes.set(new TextEncoder().encode("RIFF"), 0);
  new DataView(bytes.buffer).setUint32(4, 22, true);
  bytes.set(new TextEncoder().encode("WEBP"), 8);
  bytes.set(new TextEncoder().encode("VP8X"), 12);
  new DataView(bytes.buffer).setUint32(16, 10, true);
  bytes[20] = 0x02; // animation flag
  return bytes;
}
function minimalJpeg(): Uint8Array {
  return new Uint8Array([
    0xff,0xd8,
    0xff,0xe1,0x00,0x04,0x12,0x34, // metadata segment stripped by the preflight parser
    0xff,0xc0,0x00,0x0b,0x08,0x00,0x01,0x00,0x01,0x01,0x01,0x11,0x00,
    0xff,0xda,0x00,0x08,0x01,0x01,0x00,0x00,0x3f,0x00,
    0x01,0x02,0xff,0xd9,
  ]);
}

Deno.test("PNG structural preflight accepts canonical signature, chunks and CRCs", async () => {
  const result = await validateVdcFile(minimalPng(), "member-photo", "member.png");
  if (result.mimeType !== "image/png" || result.width !== 1 || result.height !== 1) throw new Error("PNG result mismatch");
  if (result.sha256.length !== 64) throw new Error("SHA-256 missing");
});
Deno.test("PNG structural preflight rejects corrupt CRC", async () => {
  const bytes = minimalPng(); bytes[bytes.length - 5] ^= 1;
  await new Promise<void>((resolve, reject) => {
    validateVdcFile(bytes, "member-photo", "member.png").then(() => reject(new Error("accepted corrupt CRC"))).catch(() => resolve());
  });
});
Deno.test("JPEG preflight strips APP1 metadata and preserves the image stream", async () => {
  const result = await validateVdcFile(minimalJpeg(), "member-photo", "member.jpg");
  if (result.mimeType !== "image/jpeg" || result.width !== 1 || result.height !== 1) throw new Error("JPEG result mismatch");
  if (result.bytes.some((v, i) => v === 0xff && result.bytes[i + 1] === 0xe1)) throw new Error("APP1 metadata was retained");
});
Deno.test("JPEG preflight rejects a missing EOI marker", async () => {
  const bytes = minimalJpeg().slice(0, -2);
  await new Promise<void>((resolve, reject) => {
    validateVdcFile(bytes, "member-photo", "member.jpg").then(() => reject(new Error("accepted truncated JPEG"))).catch(() => resolve());
  });
});
Deno.test("file extension and upload purpose must match detected content", async () => {
  await new Promise<void>((resolve, reject) => {
    validateVdcFile(minimalPng(), "member-photo", "member.jpg").then(() => reject(new Error("accepted extension mismatch"))).catch(() => resolve());
  });
});
Deno.test("PDF active-content markers are rejected by the conservative screen", async () => {
  const bytes = new TextEncoder().encode("%PDF-1.7\n1 0 obj << /JavaScript (alert) >> endobj\n%%EOF");
  await new Promise<void>((resolve, reject) => {
    validateVdcFile(bytes, "document", "evidence.pdf").then(() => reject(new Error("accepted active content marker"))).catch(() => resolve());
  });
});
Deno.test("plain text requires valid UTF-8 and no NUL bytes", async () => {
  const ok = await validateVdcFile(new TextEncoder().encode("Meeting minutes\n"), "document", "minutes.txt");
  if (ok.mimeType !== "text/plain") throw new Error("text result mismatch");
  await new Promise<void>((resolve, reject) => {
    validateVdcFile(new Uint8Array([0xff,0x00]), "document", "bad.txt").then(() => reject(new Error("accepted invalid text"))).catch(() => resolve());
  });
});
Deno.test("oversized files are rejected before content parsing", async () => {
  const tooLarge = new Uint8Array(15 * 1024 * 1024 + 1);
  await new Promise<void>((resolve, reject) => {
    validateVdcFile(tooLarge, "document", "large.pdf").then(() => reject(new Error("accepted oversized file"))).catch(() => resolve());
  });
});
Deno.test("Office documents fail closed until a ZIP/OOXML parser is approved", async () => {
  const fakeOffice = new Uint8Array([0x50,0x4b,0x03,0x04,0x00]);
  await new Promise<void>((resolve, reject) => {
    validateVdcFile(fakeOffice, "document", "file.docx").then(() => reject(new Error("accepted unparsed Office file"))).catch(() => resolve());
  });
});

Deno.test("streaming request reader accepts chunked bodies within the byte limit", async () => {
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      controller.enqueue(new Uint8Array([1,2]));
      controller.enqueue(new Uint8Array([3,4]));
      controller.close();
    },
  });
  const req = new Request("https://example.test/upload", { method: "POST", body, duplex: "half" } as RequestInit);
  const bytes = await readBoundedRequestBody(req, 4);
  if (bytes.length !== 4 || bytes[3] !== 4) throw new Error("bounded stream read mismatch");
});
Deno.test("streaming request reader rejects chunked bodies that exceed the limit", async () => {
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      controller.enqueue(new Uint8Array([1,2,3]));
      controller.enqueue(new Uint8Array([4,5,6]));
      controller.close();
    },
  });
  const req = new Request("https://example.test/upload", { method: "POST", body, duplex: "half" } as RequestInit);
  await new Promise<void>((resolve, reject) => {
    readBoundedRequestBody(req, 5).then(() => reject(new Error("accepted oversized chunked body"))).catch(() => resolve());
  });
});
Deno.test("streaming request reader rejects oversized declared content length", async () => {
  const req = new Request("https://example.test/upload", {
    method: "POST",
    headers: { "content-length": "100" },
    body: new Uint8Array([1]),
  });
  await new Promise<void>((resolve, reject) => {
    readBoundedRequestBody(req, 5).then(() => reject(new Error("accepted oversized declared body"))).catch(() => resolve());
  });
});
Deno.test("basic PDF header and EOF pass the preflight screen without claiming malware clearance", async () => {
  const bytes = new TextEncoder().encode("%PDF-1.7\\n1 0 obj << /Type /Catalog >> endobj\\n%%EOF");
  const result = await validateVdcFile(bytes, "document", "minutes.pdf");
  if (result.mimeType !== "application/pdf" || result.validationLevel !== "pdf-signature-and-active-token-screen-only") {
    throw new Error("PDF preflight result mismatch");
  }
});

Deno.test("animated WebP is rejected before Storage upload", async () => {
  await new Promise<void>((resolve, reject) => {
    validateVdcFile(animatedWebp(), "member-photo", "animated.webp")
      .then(() => reject(new Error("accepted animated WebP")))
      .catch(() => resolve());
  });
});
