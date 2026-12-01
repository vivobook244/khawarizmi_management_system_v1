import jsPDF from 'jspdf';
import autoTable from 'jspdf-autotable';
import * as XLSX from 'xlsx';
import { formatRupiah, formatDate } from './format';
import brandLogo from '../assets/1000022671.png?inline';

const BRAND = 'Khawarizmi.project';
const BRAND_SUB = 'Sistem Management Teknisi & Software Developer';

const headerBox = (doc, title, subtitle) => {
  const blue = [15, 61, 122];
  doc.addImage(brandLogo, 'PNG', 14, 8, 21, 21);
  doc.setTextColor(...blue);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(17);
  doc.text('KHAWARIZMI', 40, 16);
  doc.setFontSize(10);
  doc.text('PROJECT', 40, 22);
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(8);
  doc.setTextColor(100, 116, 139);
  doc.text('IT Service  |  Software Development  |  IoT Development', 40, 29);
  doc.text('Dumai, Riau  |  +62 822 5152 4351', 40, 35);
  doc.setTextColor(...blue);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(15);
  doc.text(title, 196, 16, { align: 'right', maxWidth: 85 });
  if (subtitle) {
    doc.setFont('helvetica', 'normal');
    doc.setFontSize(8);
    doc.text(subtitle, 196, 25, { align: 'right', maxWidth: 85 });
  }
  doc.setDrawColor(...blue);
  doc.setLineWidth(0.8);
  doc.line(14, 44, 196, 44);
  doc.setLineWidth(0.25);
  doc.line(14, 45.5, 196, 45.5);
  doc.setTextColor(30, 30, 30);
};

const terbilang = (value) => {
  const n = Math.floor(Math.abs(Number(value) || 0));
  const words = ['', 'satu', 'dua', 'tiga', 'empat', 'lima', 'enam', 'tujuh', 'delapan', 'sembilan', 'sepuluh', 'sebelas'];
  const say = (num) => {
    if (num < 12) return words[num];
    if (num < 20) return `${say(num - 10)} belas`;
    if (num < 100) return `${say(Math.floor(num / 10))} puluh ${say(num % 10)}`.trim();
    if (num < 200) return `seratus ${say(num - 100)}`.trim();
    if (num < 1000) return `${say(Math.floor(num / 100))} ratus ${say(num % 100)}`.trim();
    if (num < 2000) return `seribu ${say(num - 1000)}`.trim();
    if (num < 1000000) return `${say(Math.floor(num / 1000))} ribu ${say(num % 1000)}`.trim();
    if (num < 1000000000) return `${say(Math.floor(num / 1000000))} juta ${say(num % 1000000)}`.trim();
    if (num < 1000000000000) return `${say(Math.floor(num / 1000000000))} miliar ${say(num % 1000000000)}`.trim();
    return `${say(Math.floor(num / 1000000000000))} triliun ${say(num % 1000000000000)}`.trim();
  };
  return n === 0 ? 'Nol rupiah' : `${say(n).replace(/\s+/g, ' ').trim()} rupiah`;
};

const drawDocumentHeader = (doc, title, number) => {
  const blue = [15, 61, 122];
  doc.addImage(brandLogo, 'PNG', 14, 8, 21, 21);
  doc.setTextColor(...blue);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(17);
  doc.text('KHAWARIZMI', 40, 16);
  doc.setFontSize(10);
  doc.text('PROJECT', 40, 22);
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(8);
  doc.setTextColor(100, 116, 139);
  doc.text('IT Service  |  Software Development  |  IoT Development', 40, 29);
  doc.text('Dumai, Riau  |  +62 822 5152 4351', 40, 35);
  doc.setTextColor(...blue);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(19);
  doc.text(title, 196, 18, { align: 'right', maxWidth: 100 });
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(9);
  doc.text(`No. Dokumen: ${number || '-'}`, 196, 30, { align: 'right' });
  doc.setDrawColor(...blue);
  doc.setLineWidth(0.8);
  doc.line(14, 45, 196, 45);
  doc.setLineWidth(0.25);
  doc.line(14, 46.5, 196, 46.5);
};

const drawField = (doc, label, value, y, options = {}) => {
  const blue = [15, 61, 122];
  doc.setTextColor(...blue);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(options.fontSize || 10);
  doc.text(label, 16, y);
  const labelWidth = doc.getTextWidth(label) + 4;
  doc.setFont('helvetica', 'normal');
  const x = Math.min(16 + labelWidth, options.maxX || 90);
  const right = options.right || 194;
  if (value) {
    const lines = doc.splitTextToSize(String(value), right - x - 2);
    doc.text(lines, x, y);
    doc.setDrawColor(37, 99, 175);
    doc.line(x, y + 2, right, y + 2);
    return y + Math.max(9, lines.length * 5 + 4);
  }
  doc.setDrawColor(37, 99, 175);
  doc.line(x, y + 2, right, y + 2);
  return y + 14;
};


const RECEIVER_SIGNATURE = 'data:image/png;base64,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';

const drawPaidReceipt = (doc, { number, customerName, amount, paymentDescription, latestPayment = {} }) => {
  const blue = [15, 61, 122];
  drawDocumentHeader(doc, 'KUITANSI PEMBAYARAN', number);
  let y = 66;
  y = drawField(doc, 'Sudah diterima dari:', customerName || '-', y);
  y = drawField(doc, 'Uang sejumlah (angka):', formatRupiah(amount), y);
  y = drawField(doc, 'Terbilang:', terbilang(amount), y);
  y = drawField(doc, 'Untuk pembayaran:', paymentDescription, y + 1);
  y += 2;

  doc.setTextColor(...blue);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(10);
  doc.text('Jenis pembayaran:', 16, y);
  const paymentNote = String(latestPayment.notes || '').toLowerCase();
  const kind = paymentNote.includes('dp') ? 'Uang muka (DP)' : paymentNote.includes('termin') ? 'Termin' : 'Pelunasan';
  const kinds = ['Uang muka (DP)', 'Termin', 'Pelunasan', 'Lainnya'];
  const drawCheck = (x, label, checked) => {
    doc.rect(x, y + 5, 4, 4);
    if (checked) {
      doc.setLineWidth(0.7);
      doc.line(x + 0.7, y + 7, x + 1.7, y + 8);
      doc.line(x + 1.7, y + 8, x + 3.4, y + 5.8);
      doc.setLineWidth(0.2);
    }
    doc.setFont('helvetica', 'normal');
    doc.text(label, x + 7, y + 8.5);
  };
  [18, 67, 112, 158].forEach((x, i) => drawCheck(x, kinds[i], kind === kinds[i]));
  y += 22;

  doc.setFont('helvetica', 'bold');
  doc.text('Metode pembayaran:', 16, y);
  const method = String(latestPayment.payment_method || '').toLowerCase();
  const methods = ['Transfer', 'Tunai', 'Lainnya'];
  [18, 70, 119].forEach((x, i) => {
    doc.rect(x, y + 5, 4, 4);
    const selected = i === 0 ? method === 'transfer' : i === 1 ? method === 'tunai' : !['transfer', 'tunai'].includes(method);
    if (selected) {
      doc.line(x + 0.7, y + 7, x + 1.7, y + 8);
      doc.line(x + 1.7, y + 8, x + 3.4, y + 5.8);
    }
    doc.setFont('helvetica', 'normal');
    doc.text(methods[i], x + 7, y + 8.5);
  });
  y += 22;
  const paymentDate = latestPayment.payment_date || latestPayment.created_at;
  y = drawField(doc, 'Tanggal pembayaran:', paymentDate ? formatDate(paymentDate) : '', y);
  y += 18;

  doc.setFont('helvetica', 'normal');
  doc.setTextColor(...blue);
  doc.setFontSize(10);
  doc.text(`Dumai, ${paymentDate ? formatDate(paymentDate) : ''}`, 130, y, { maxWidth: 64 });
  doc.text('Penerima,', 130, y + 10);
  doc.addImage(RECEIVER_SIGNATURE, 'PNG', 145, y + 15, 30, 13);
  doc.line(130, y + 42, 194, y + 42);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(9);
  doc.text('KHAWARIZMI PROJECT', 105, 285, { align: 'center' });
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(8);
  doc.setTextColor(100, 116, 139);
  doc.text('Terima kasih atas kepercayaan Anda.', 105, 291, { align: 'center' });
  return doc;
};

export const exportInvoiceService = (service, spareparts = [], payments = []) => {
  const doc = new jsPDF();
  const isPaid = String(service.payment_status || '').toLowerCase() === 'lunas';
  const total = Number(service.estimated_total) || (Number(service.service_fee) || 0) + spareparts.reduce((sum, part) =>
    sum + (Number(part.subtotal) || (Number(part.quantity) || 0) * (Number(part.price) || 0)), 0);
  const paid = payments.reduce((sum, payment) => sum + (Number(payment.amount) || 0), 0);
  const remaining = Math.max(0, total - paid);
  const latestPayment = payments[0] || {};
  const blue = [15, 61, 122];

  drawDocumentHeader(doc, isPaid ? 'KUITANSI PEMBAYARAN' : 'INVOICE SERVICE', service.invoice_number);

  if (isPaid) {
    return drawPaidReceipt(doc, {
      number: service.invoice_number,
      customerName: service.customer_name,
      amount: paid || total,
      paymentDescription: `Jasa service ${service.device || 'perangkat'} - ${service.invoice_number || ''}`,
      latestPayment,
    });
  }

  let y = 58;
  doc.setTextColor(...blue);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(11);
  doc.text('TAGIHAN KEPADA', 16, y);
  y += 7;
  doc.setFont('helvetica', 'normal');
  doc.setTextColor(35, 45, 60);
  doc.setFontSize(10);
  doc.text(service.customer_name || '-', 16, y); y += 6;
  doc.text(`Tanggal service: ${formatDate(service.service_date)}`, 16, y); y += 6;
  doc.text(`Perangkat: ${service.device || '-'}`, 16, y); y += 8;
  if (service.problem) {
    doc.setFont('helvetica', 'bold'); doc.text('Keluhan:', 16, y); y += 5;
    doc.setFont('helvetica', 'normal');
    const lines = doc.splitTextToSize(String(service.problem), 178);
    doc.text(lines, 16, y); y += lines.length * 5 + 3;
  }
  if (service.actions) {
    doc.setFont('helvetica', 'bold'); doc.text('Detail Pekerjaan / Tindakan:', 16, y); y += 5;
    doc.setFont('helvetica', 'normal');
    const lines = doc.splitTextToSize(String(service.actions), 178);
    doc.text(lines, 16, y); y += lines.length * 5 + 3;
  }
  if (service.notes) {
    doc.setFont('helvetica', 'bold'); doc.text('Keterangan Tambahan:', 16, y); y += 5;
    doc.setFont('helvetica', 'normal');
    const lines = doc.splitTextToSize(String(service.notes), 178);
    doc.text(lines, 16, y); y += lines.length * 5 + 3;
  }
  if (service.work_status || service.estimated_duration) {
    doc.setFont('helvetica', 'normal');
    doc.setFontSize(9);
    const jobInfo = [
      service.work_status ? `Status Pengerjaan: ${service.work_status}` : '',
      service.estimated_duration ? `Durasi: ${service.estimated_duration}` : '',
    ].filter(Boolean).join('  |  ');
    doc.text(jobInfo, 16, y);
    y += 8;
  }

  const rows = spareparts.map((part, index) => [
    index + 1,
    part.sparepart_name || 'Sparepart',
    Number(part.quantity) || 0,
    formatRupiah(part.price),
    formatRupiah(Number(part.subtotal) || (Number(part.quantity) || 0) * (Number(part.price) || 0)),
  ]);
  rows.push([rows.length + 1, 'Biaya Jasa Service', 1, formatRupiah(service.service_fee), formatRupiah(service.service_fee)]);
  autoTable(doc, {
    startY: y,
    head: [['#', 'Deskripsi / Sparepart Diganti', 'Qty', 'Harga', 'Subtotal']],
    body: rows,
    theme: 'grid',
    headStyles: { fillColor: blue, textColor: 255, fontSize: 9 },
    bodyStyles: { fontSize: 9, textColor: [35, 45, 60] },
    columnStyles: { 0: { cellWidth: 10 }, 2: { cellWidth: 14, halign: 'center' } },
    margin: { left: 16, right: 16 },
  });

  let afterY = doc.lastAutoTable.finalY + 10;
  doc.setTextColor(...blue);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(11);
  doc.text(`Total tagihan: ${formatRupiah(total)}`, 194, afterY, { align: 'right' });
  afterY += 7;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(10);
  doc.text(`Sudah dibayar: ${formatRupiah(paid)}`, 194, afterY, { align: 'right' });
  afterY += 7;
  doc.setFont('helvetica', 'bold');
  doc.text(`Sisa tagihan: ${formatRupiah(remaining)}`, 194, afterY, { align: 'right' });
  afterY += 14;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(9);
  doc.setTextColor(100, 116, 139);
  doc.text('Mohon lakukan pembayaran sesuai sisa tagihan. Terima kasih.', 16, afterY);
  return doc;
};
export const exportInvoiceProject = (project, rabItems, payments = []) => {
  const doc = new jsPDF();
  const isPaid = String(project.payment_status || '').toLowerCase() === 'lunas';
  const total = Number(project.estimated_total) || 0;
  const paid = payments.reduce((sum, payment) => sum + (Number(payment.amount) || 0), 0);
  const remaining = Math.max(0, total - paid);
  const latestPayment = payments[0] || {};

  if (isPaid) {
    return drawPaidReceipt(doc, {
      number: project.invoice_number,
      customerName: project.customer_name,
      amount: paid || total,
      paymentDescription: `Pengembangan software ${project.title || '-'} - ${project.invoice_number || ''}`,
      latestPayment,
    });
  }

  headerBox(doc, 'INVOICE SOFTWARE PROJECT', `No: ${project.invoice_number || '-'}`);
  let y = 56;
  doc.setFontSize(10);
  doc.setFont('helvetica', 'bold');
  doc.text('Kepada Yth:', 14, y); y += 6;
  doc.setFont('helvetica', 'normal');
  doc.text(project.customer_name || '-', 14, y); y += 5;
  y += 2;
  doc.text(`Tanggal: ${formatDate(project.project_date)}`, 14, y); y += 5;
  doc.text(`Nama Project: ${project.title}`, 14, y); y += 5;
  doc.text(`Jenis: ${project.software_type}`, 14, y); y += 8;

  const rows = [];
  if (rabItems && rabItems.length) {
    rabItems.forEach((it, i) => {
      rows.push([i + 1, it.name, it.quantity, formatRupiah(it.price), formatRupiah(it.subtotal)]);
    });
  } else {
    rows.push([1, project.title, 1, formatRupiah(total), formatRupiah(total)]);
  }

  autoTable(doc, {
    startY: y,
    head: [['#', 'Deskripsi', 'Qty', 'Harga', 'Subtotal']],
    body: rows,
    theme: 'grid',
    headStyles: { fillColor: [28, 107, 245], textColor: 255, fontSize: 9 },
    bodyStyles: { fontSize: 9 },
    columnStyles: { 0: { cellWidth: 12 }, 2: { cellWidth: 16, halign: 'center' } },
  });

  let afterY = doc.lastAutoTable.finalY + 8;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(11);
  doc.text(`Nilai Project: ${formatRupiah(total)}`, 130, afterY); afterY += 6;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(10);
  doc.text(`Sudah Dibayar: ${formatRupiah(paid)}`, 130, afterY); afterY += 6;
  doc.text(`Sisa Pembayaran: ${formatRupiah(remaining)}`, 130, afterY); afterY += 6;
  doc.text(`Status Pembayaran: ${project.payment_status || 'Belum bayar'}`, 130, afterY);
  afterY += 14;
  doc.setFontSize(9);
  doc.text('Mohon lakukan pembayaran sesuai sisa tagihan. Terima kasih.', 14, afterY);
  doc.text('Khawarizmi.project', 14, afterY + 5);
  return doc;
};

export const exportRabPdf = (project, rab, rabItems) => {
  const doc = new jsPDF();
  headerBox(doc, 'RAB (Rencana Anggaran Biaya)', project.title);

  let y = 56;
  doc.setFontSize(10);
  doc.setFont('helvetica', 'normal');
  doc.text(`Customer: ${project.customer_name}`, 14, y); y += 5;
  doc.text(`Project: ${project.title}`, 14, y); y += 5;
  doc.text(`Tanggal: ${formatDate(project.project_date)}`, 14, y); y += 8;

  const rows = rabItems.map((it, i) => [
    i + 1, it.name, it.category || '-', it.quantity, formatRupiah(it.price), formatRupiah(it.subtotal),
  ]);

  autoTable(doc, {
    startY: y,
    head: [['#', 'Nama Item', 'Kategori', 'Qty', 'Harga', 'Subtotal']],
    body: rows,
    theme: 'grid',
    headStyles: { fillColor: [28, 107, 245], textColor: 255, fontSize: 9 },
    bodyStyles: { fontSize: 9 },
  });

  let afterY = doc.lastAutoTable.finalY + 8;
  const itemsTotal = rabItems.reduce((a, it) => a + (Number(it.subtotal) || 0), 0);
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(10);
  doc.text(`Total Item: ${formatRupiah(itemsTotal)}`, 120, afterY); afterY += 6;
  doc.text(`Biaya Tambahan: ${formatRupiah(rab.additional_cost || 0)}`, 120, afterY); afterY += 6;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(12);
  doc.text(`Grand Total: ${formatRupiah(rab.grand_total || 0)}`, 120, afterY);

  return doc;
};

export const exportProposalPdf = (proposal, items) => {
  const doc = new jsPDF();
  headerBox(doc, 'PROPOSAL PENAWARAN', proposal.title);

  let y = 56;
  doc.setFontSize(10);
  doc.setFont('helvetica', 'normal');
  doc.text(`Kepada: ${proposal.customer_name}`, 14, y); y += 5;
  doc.text(`Tanggal: ${formatDate(proposal.proposal_date)}`, 14, y); y += 5;
  doc.text(`Jenis: ${proposal.proposal_type === 'service_package' ? 'Paket Service' : 'Software Development'}`, 14, y); y += 8;

  doc.setFont('helvetica', 'bold');
  doc.text('Deskripsi', 14, y); y += 5;
  doc.setFont('helvetica', 'normal');
  const desc = doc.splitTextToSize(proposal.description || '-', 180);
  doc.text(desc, 14, y); y += desc.length * 5 + 3;

  if (proposal.features) {
    doc.setFont('helvetica', 'bold');
    doc.text('Fitur', 14, y); y += 5;
    doc.setFont('helvetica', 'normal');
    const f = doc.splitTextToSize(proposal.features, 180);
    doc.text(f, 14, y); y += f.length * 5 + 3;
  }
  if (proposal.technologies) {
    doc.setFont('helvetica', 'bold');
    doc.text('Teknologi', 14, y); y += 5;
    doc.setFont('helvetica', 'normal');
    doc.text(proposal.technologies, 14, y); y += 8;
  }

  const rows = items.map((it, i) => [i + 1, it.name, it.description || '-', formatRupiah(it.price)]);
  if (rows.length === 0) {
    rows.push([1, proposal.title, proposal.description || '-', formatRupiah(proposal.price)]);
  }

  autoTable(doc, {
    startY: y,
    head: [['#', 'Item', 'Deskripsi', 'Harga']],
    body: rows,
    theme: 'grid',
    headStyles: { fillColor: [28, 107, 245], textColor: 255, fontSize: 9 },
    bodyStyles: { fontSize: 9 },
  });

  let afterY = doc.lastAutoTable.finalY + 8;
  const total = items.length ? items.reduce((a, it) => a + (Number(it.price) || 0), 0) : Number(proposal.price || 0);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(12);
  doc.text(`Total Penawaran: ${formatRupiah(total)}`, 120, afterY);

  return doc;
};

const downloadDoc = (doc, filename) => {
  doc.save(filename);
};

export const downloadServiceInvoice = (service, spareparts, payments = []) => {
  const isPaid = String(service.payment_status || '').toLowerCase() === 'lunas';
  const prefix = isPaid ? 'Kuitansi' : 'Invoice';
  downloadDoc(exportInvoiceService(service, spareparts, payments), `${prefix}-${service.invoice_number || service.id}.pdf`);
};

export const downloadProjectInvoice = (project, rabItems, payments = []) => {
  const isPaid = String(project.payment_status || '').toLowerCase() === 'lunas';
  const prefix = isPaid ? 'Kuitansi' : 'Invoice';
  downloadDoc(exportInvoiceProject(project, rabItems, payments), `${prefix}-${project.invoice_number || project.id}.pdf`);
};

export const downloadRabPdf = (project, rab, rabItems) => {
  downloadDoc(exportRabPdf(project, rab, rabItems), `RAB-${project.title}.pdf`);
};

export const downloadProposalPdf = (proposal, items) => {
  downloadDoc(exportProposalPdf(proposal, items), `Proposal-${proposal.title}.pdf`);
};

const exportSheet = (data, filename, sheetName = 'Sheet1') => {
  const ws = XLSX.utils.json_to_sheet(data);
  const wb = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(wb, ws, sheetName);
  XLSX.writeFile(wb, filename);
};

export const exportServicesExcel = (services) => {
  const data = services.map((s) => ({
    'No Invoice': s.invoice_number || '-',
    Customer: s.customer_name,
    Perangkat: s.device,
    Permasalahan: s.problem || '',
    'Status Pengerjaan': s.work_status,
    'Status Pembayaran': s.payment_status,
    'Biaya Jasa': Number(s.service_fee) || 0,
    'Estimasi Total': Number(s.estimated_total) || 0,
    'Tanggal Service': formatDate(s.service_date),
    Catatan: s.notes || '',
  }));
  exportSheet(data, 'Laporan-Service.xlsx', 'Service');
};

export const exportProjectsExcel = (projects) => {
  const data = projects.map((p) => ({
    Customer: p.customer_name,
    'Nama Project': p.title,
    'Jenis Software': p.software_type,
    'Status Project': p.work_status,
    'Status Pembayaran': p.payment_status,
    'Total Project': Number(p.estimated_total) || 0,
    'Tanggal Project': formatDate(p.project_date),
    Catatan: p.notes || '',
  }));
  exportSheet(data, 'Laporan-Software.xlsx', 'Projects');
};

export const exportProposalsExcel = (proposals) => {
  const data = proposals.map((p) => ({
    Customer: p.customer_name,
    Judul: p.title,
    Jenis: p.proposal_type === 'service_package' ? 'Paket Service' : 'Software Development',
    'Skema Bisnis': p.business_scheme || '',
    Harga: Number(p.price) || 0,
    'Estimasi Durasi': p.estimated_duration || '',
    Tanggal: formatDate(p.proposal_date),
  }));
  exportSheet(data, 'Laporan-Proposal.xlsx', 'Proposal');
};
