#!/usr/bin/env swift
import Foundation
import PDFKit

// Offline native macOS PDFKit page-text extractor for Charles Pro.
// Mirrors ParaLLM's CaseLawSessionStore.swift (25 MB cap, positional [PDF p. N] numbering).

let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: pdf_extract.swift <pdf_path> [start_page] [end_page]\n", stderr)
    exit(2)
}

let pdfURL = URL(fileURLWithPath: args[1])
let startArg = args.count >= 3 ? Int(args[2]) : nil
let endArg = args.count >= 4 ? Int(args[3]) : nil

guard let bytes = try? Data(contentsOf: pdfURL), !bytes.isEmpty, bytes.count <= 25_000_000 else {
    fputs("ERR: PDF missing, empty, or exceeds 25 MB limit.\n", stderr)
    exit(1)
}

guard let doc = PDFDocument(data: bytes), doc.pageCount > 0 else {
    fputs("ERR: Unable to open PDF document.\n", stderr)
    exit(1)
}

let firstPage = max(1, min(startArg ?? 1, doc.pageCount))
let lastPage = max(firstPage, min(endArg ?? doc.pageCount, doc.pageCount))

var pages: [[String: Any]] = []
var unreadable: [Int] = []

for p in firstPage...lastPage {
    let raw = doc.page(at: p - 1)?.string ?? ""
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
        unreadable.append(p)
    } else {
        pages.append(["page": p, "text": trimmed])
    }
}

let payload: [String: Any] = [
    "page_count": doc.pageCount,
    "start_page": firstPage,
    "end_page": lastPage,
    "pages": pages,
    "unreadable_pages": unreadable
]

let json = try JSONSerialization.data(withJSONObject: payload, options: [])
if let text = String(data: json, encoding: .utf8) {
    print(text)
}
