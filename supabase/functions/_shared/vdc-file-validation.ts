export type VdcUploadKind = "member-photo" | "document";

export type ValidatedVdcFile = {
  mimeType: "image/jpeg" | "image/png" | "image/webp" | "application/pdf" | "text/plain";
  extension: "jpg" | "png" | "webp" | "pdf" | "txt";
  bytes: Uint8Array;
  sha256: string;
  width?: number;
  height?: number;
  validationLevel: "raster-container-preflight-and-selected-metadata-stripped" | "pdf-signature-and-active-token-screen-only" | "utf8-text";
};

const PHOTO_LIMIT = 5 * 1024 * 1024;
const DOCUMENT_LIMIT = 15 * 1024 * 1024;
const MAX_IMAGE_PIXELS = 20_000_000;
const PDF_ACTIVE_TOKENS = [
  /\/JavaScript\b/i, /\/JS\b/i, /\/Launch\b/i, /\/EmbeddedFile\b/i,
  /\/RichMedia\b/i, /\/OpenAction\b/i, /\/AA\b/i, /\/SubmitForm\b/i,
  /\/ImportData\b/i, /\/GoToR\b/i,
];

function fail(code: string): never { throw new TypeError(code); }
function ascii(bytes: Uint8Array, start: number, length: number): string {
  return String.fromCharCode(...bytes.subarray(start, start + length));
}
function u32be(bytes: Uint8Array, at: number): number {
  return ((bytes[at] << 24) | (bytes[at + 1] << 16) | (bytes[at + 2] << 8) | bytes[at + 3]) >>> 0;
}
function u32le(bytes: Uint8Array, at: number): number {
  return (bytes[at] | (bytes[at + 1] << 8) | (bytes[at + 2] << 16) | (bytes[at + 3] << 24)) >>> 0;
}
function crc32(bytes: Uint8Array): number {
  let crc = 0xffffffff;
  for (const byte of bytes) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit++) crc = (crc >>> 1) ^ ((crc & 1) ? 0xedb88320 : 0);
  }
  return (crc ^ 0xffffffff) >>> 0;
}
function concat(parts: Uint8Array[]): Uint8Array {
  const total = parts.reduce((sum, part) => sum + part.length, 0);
  const out = new Uint8Array(total);
  let offset = 0;
  for (const part of parts) { out.set(part, offset); offset += part.length; }
  return out;
}
function checkDimensions(width: number, height: number) {
  if (!width || !height || width > 20_000 || height > 20_000 || width * height > MAX_IMAGE_PIXELS) {
    fail("IMAGE_DIMENSIONS_REJECTED");
  }
}
function png(bytes: Uint8Array) {
  const signature = [137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < 45 || signature.some((v, i) => bytes[i] !== v)) fail("PNG_SIGNATURE_INVALID");
  let offset = 8, seenHeader = false, seenData = false, seenEnd = false;
  let width = 0, height = 0;
  const kept: Uint8Array[] = [bytes.subarray(0, 8)];
  while (offset < bytes.length) {
    if (offset + 12 > bytes.length) fail("PNG_TRUNCATED_CHUNK");
    const length = u32be(bytes, offset);
    if (length > bytes.length - offset - 12) fail("PNG_TRUNCATED_CHUNK");
    const type = ascii(bytes, offset + 4, 4);
    const end = offset + 12 + length;
    const chunkBody = bytes.subarray(offset + 4, end - 4);
    if (crc32(chunkBody) !== u32be(bytes, end - 4)) fail("PNG_CRC_INVALID");
    if (!seenHeader && type !== "IHDR") fail("PNG_HEADER_ORDER_INVALID");
    if (type === "IHDR") {
      if (seenHeader || length !== 13) fail("PNG_HEADER_INVALID");
      width = u32be(bytes, offset + 8); height = u32be(bytes, offset + 12);
      checkDimensions(width, height); seenHeader = true;
    } else if (type === "IDAT") seenData = true;
    else if (type === "IEND") {
      if (length !== 0 || !seenData || end !== bytes.length) fail("PNG_END_INVALID");
      seenEnd = true;
    } else if (type === "acTL" || type === "fcTL" || type === "fdAT") fail("PNG_ANIMATION_NOT_ALLOWED");
    // Retain only image-critical chunks and the palette/transparency/color
    // chunks needed to display pixels. EXIF/text/time/unknown ancillary data is stripped.
    if (["IHDR", "PLTE", "tRNS", "IDAT", "IEND", "sRGB", "gAMA", "cHRM"].includes(type)) {
      kept.push(bytes.subarray(offset, end));
    }
    offset = end;
    if (seenEnd && offset !== bytes.length) fail("PNG_TRAILING_DATA");
  }
  if (!seenHeader || !seenData || !seenEnd) fail("PNG_STRUCTURE_INVALID");
  return { bytes: concat(kept), width, height };
}
function jpeg(bytes: Uint8Array) {
  if (bytes.length < 16 || bytes[0] !== 0xff || bytes[1] !== 0xd8
    || bytes[bytes.length - 2] !== 0xff || bytes[bytes.length - 1] !== 0xd9) fail("JPEG_SIGNATURE_OR_END_INVALID");
  let offset = 2, width = 0, height = 0, sawScan = false, scanStart = -1;
  const headerParts: Uint8Array[] = [bytes.subarray(0, 2)];
  const sof = new Set([0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf]);
  while (offset < bytes.length - 2) {
    if (bytes[offset] !== 0xff) fail("JPEG_MARKER_INVALID");
    while (bytes[offset] === 0xff) offset++;
    const marker = bytes[offset++];
    if (marker === 0xda) {
      if (!width || offset + 2 > bytes.length) fail("JPEG_SCAN_INVALID");
      const length = (bytes[offset] << 8) | bytes[offset + 1];
      if (length < 2 || offset + length > bytes.length) fail("JPEG_SCAN_INVALID");
      headerParts.push(bytes.subarray(offset - 2, offset + length));
      scanStart = offset + length;
      sawScan = true;
      break;
    }
    if (marker === 0xd9 || marker === 0xd8 || (marker >= 0xd0 && marker <= 0xd7) || marker === 0x01) {
      headerParts.push(bytes.subarray(offset - 2, offset)); continue;
    }
    if (offset + 2 > bytes.length) fail("JPEG_SEGMENT_TRUNCATED");
    const length = (bytes[offset] << 8) | bytes[offset + 1];
    if (length < 2 || offset + length > bytes.length) fail("JPEG_SEGMENT_TRUNCATED");
    if (sof.has(marker)) {
      if (length < 8) fail("JPEG_FRAME_INVALID");
      height = (bytes[offset + 3] << 8) | bytes[offset + 4];
      width = (bytes[offset + 5] << 8) | bytes[offset + 6];
      checkDimensions(width, height);
    }
    // Strip EXIF/XMP (APP1), Photoshop metadata (APP13), and comments.
    if (marker !== 0xe1 && marker !== 0xed && marker !== 0xfe) {
      headerParts.push(bytes.subarray(offset - 2, offset + length));
    }
    offset += length;
  }
  if (!sawScan) fail("JPEG_SCAN_MISSING");
  // Keep the entropy-coded stream unchanged. The terminal EOI is required
  // and trailing bytes are rejected, so the browser never receives an appended payload.
  return { bytes: concat([...headerParts, bytes.subarray(scanStart)]), width, height };
}
function webp(bytes: Uint8Array) {
  if (bytes.length < 30 || ascii(bytes, 0, 4) !== "RIFF" || ascii(bytes, 8, 4) !== "WEBP"
    || u32le(bytes, 4) !== bytes.length - 8) fail("WEBP_CONTAINER_INVALID");
  let offset = 12, width = 0, height = 0, hasImage = false;
  const chunks: Uint8Array[] = [];
  while (offset < bytes.length) {
    if (offset + 8 > bytes.length) fail("WEBP_CHUNK_TRUNCATED");
    const type = ascii(bytes, offset, 4), length = u32le(bytes, offset + 4);
    const padded = length + (length & 1), end = offset + 8 + padded;
    if (end > bytes.length) fail("WEBP_CHUNK_TRUNCATED");
    const data = bytes.subarray(offset + 8, offset + 8 + length);
    if (offset === 12 && !["VP8X", "VP8 ", "VP8L"].includes(type)) fail("WEBP_FIRST_CHUNK_INVALID");
    if (type === "VP8X") {
      if (length !== 10) fail("WEBP_EXTENDED_HEADER_INVALID");
      if ((data[0] & 0x02) !== 0) fail("WEBP_ANIMATION_NOT_ALLOWED");
      width = 1 + data[4] + (data[5] << 8) + (data[6] << 16);
      height = 1 + data[7] + (data[8] << 8) + (data[9] << 16);
      checkDimensions(width, height);
    } else if (type === "VP8 ") {
      if (length < 10 || data[3] !== 0x9d || data[4] !== 0x01 || data[5] !== 0x2a) fail("WEBP_LOSSY_FRAME_INVALID");
      width = ((data[7] & 0x3f) << 8) | data[6];
      height = ((data[9] & 0x3f) << 8) | data[8];
      checkDimensions(width, height); hasImage = true;
    } else if (type === "VP8L") {
      if (length < 5 || data[0] !== 0x2f) fail("WEBP_LOSSLESS_FRAME_INVALID");
      width = 1 + data[1] + ((data[2] & 0x3f) << 8);
      height = 1 + (data[2] >> 6) + (data[3] << 2) + ((data[4] & 0x0f) << 10);
      checkDimensions(width, height); hasImage = true;
    }
    if (type === "ANIM" || type === "ANMF") fail("WEBP_ANIMATION_NOT_ALLOWED");
    if (type === "VP8 " || type === "VP8L") hasImage = true;
    if (type !== "EXIF" && type !== "XMP " && type !== "ICCP") {
      if (type === "VP8X") {
        const clean = data.slice(); clean[0] &= ~0x2c;
        const head = new Uint8Array(8); head.set(bytes.subarray(offset, offset + 8));
        chunks.push(concat([head, clean, (length & 1) ? new Uint8Array([0]) : new Uint8Array()]));
      } else chunks.push(bytes.subarray(offset, end));
    }
    offset = end;
  }
  if (!hasImage || !width || !height) fail("WEBP_IMAGE_CHUNK_MISSING");
  const body = concat(chunks), header = bytes.subarray(0, 12).slice();
  new DataView(header.buffer).setUint32(4, body.length + 4, true);
  return { bytes: concat([header, body]), width, height };
}
function pdf(bytes: Uint8Array) {
  if (bytes.length < 16 || ascii(bytes, 0, 5) !== "%PDF-" || !ascii(bytes, Math.max(0, bytes.length - 2048), Math.min(2048, bytes.length)).includes("%%EOF")) {
    fail("PDF_STRUCTURE_INVALID");
  }
  const text = new TextDecoder("latin1").decode(bytes);
  if (PDF_ACTIVE_TOKENS.some((pattern) => pattern.test(text))) fail("PDF_ACTIVE_CONTENT_REJECTED");
  return { bytes, validationLevel: "pdf-signature-and-active-token-screen-only" as const };
}
function plainText(bytes: Uint8Array) {
  if (!bytes.length || bytes.includes(0)) fail("TEXT_CONTENT_INVALID");
  let text: string;
  try { text = new TextDecoder("utf-8", { fatal: true }).decode(bytes); }
  catch { fail("TEXT_ENCODING_INVALID"); }
  if (/[\u0001-\u0008\u000b\u000c\u000e-\u001f]/.test(text)) fail("TEXT_CONTROL_CHARACTERS_REJECTED");
  return { bytes, validationLevel: "utf8-text" as const };
}

export async function readBoundedRequestBody(req: Request, maxBytes: number): Promise<Uint8Array> {
  if (!Number.isSafeInteger(maxBytes) || maxBytes < 1) fail("BODY_LIMIT_INVALID");
  const declared = req.headers.get("content-length");
  if (declared !== null) {
    if (!/^\d+$/.test(declared)) fail("CONTENT_LENGTH_INVALID");
    if (Number(declared) > maxBytes) fail("FILE_TOO_LARGE");
  }
  if (!req.body) fail("REQUEST_BODY_REQUIRED");
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      if (!value) continue;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel("FILE_TOO_LARGE");
        fail("FILE_TOO_LARGE");
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  if (total === 0) fail("FILE_EMPTY");
  return concat(chunks);
}

export async function validateVdcFile(
  bytes: Uint8Array,
  kind: VdcUploadKind,
  originalFileName: string,
): Promise<ValidatedVdcFile> {
  const limit = kind === "member-photo" ? PHOTO_LIMIT : DOCUMENT_LIMIT;
  if (!(bytes instanceof Uint8Array) || bytes.length === 0) fail("FILE_EMPTY");
  if (bytes.length > limit) fail("FILE_TOO_LARGE");
  if (typeof originalFileName !== "string" || originalFileName.length < 1 || originalFileName.length > 180
    || /[\\/\u0000-\u001f]/.test(originalFileName)) fail("FILE_NAME_INVALID");
  const lower = originalFileName.toLowerCase();
  let detected: ValidatedVdcFile;
  if (bytes[0] === 0xff && bytes[1] === 0xd8) {
    if (!["member-photo", "document"].includes(kind) || !lower.endsWith(".jpg") && !lower.endsWith(".jpeg")) fail("FILE_EXTENSION_OR_KIND_MISMATCH");
    const parsed = jpeg(bytes);
    detected = { mimeType: "image/jpeg", extension: "jpg", ...parsed, sha256: "", validationLevel: "raster-container-preflight-and-selected-metadata-stripped" };
  } else if (bytes[0] === 137 && ascii(bytes, 1, 3) === "PNG") {
    if (!["member-photo", "document"].includes(kind) || !lower.endsWith(".png")) fail("FILE_EXTENSION_OR_KIND_MISMATCH");
    const parsed = png(bytes);
    detected = { mimeType: "image/png", extension: "png", ...parsed, sha256: "", validationLevel: "raster-container-preflight-and-selected-metadata-stripped" };
  } else if (ascii(bytes, 0, 4) === "RIFF" && ascii(bytes, 8, 4) === "WEBP") {
    if (kind !== "member-photo" || !lower.endsWith(".webp")) fail("FILE_EXTENSION_OR_KIND_MISMATCH");
    const parsed = webp(bytes);
    detected = { mimeType: "image/webp", extension: "webp", ...parsed, sha256: "", validationLevel: "raster-container-preflight-and-selected-metadata-stripped" };
  } else if (ascii(bytes, 0, 5) === "%PDF-") {
    if (kind !== "document" || !lower.endsWith(".pdf")) fail("FILE_EXTENSION_OR_KIND_MISMATCH");
    const parsed = pdf(bytes);
    detected = { mimeType: "application/pdf", extension: "pdf", ...parsed, sha256: "" };
  } else {
    if (kind !== "document" || !lower.endsWith(".txt")) fail("FILE_TYPE_NOT_SUPPORTED");
    const parsed = plainText(bytes);
    detected = { mimeType: "text/plain", extension: "txt", ...parsed, sha256: "" };
  }
  const digestInput = new Uint8Array(detected.bytes);
  const digest = await crypto.subtle.digest("SHA-256", digestInput.buffer as ArrayBuffer);
  detected.sha256 = Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
  return detected;
}
