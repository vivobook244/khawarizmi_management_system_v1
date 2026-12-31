import { useEffect, useMemo, useState } from 'react';
import { supabase } from '../lib/supabaseClient';
import { useToast } from '../components/Toast';
import Modal from '../components/Modal';
import SearchInput from '../components/SearchInput';
import { Field, TextInput, TextArea, Select } from '../components/FormFields';
import { formatRupiah, toRupiahInput, parseRupiahInput, formatDateShort } from '../lib/format';
import { Plus, Package, Wallet, CreditCard, Eye, Trash2, Pencil } from 'lucide-react';

const today = () => new Date().toISOString().slice(0, 10);

export default function ProcurementPage() {
  const toast = useToast();
  const [rows, setRows] = useState([]);
  const [parts, setParts] = useState([]);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState('');
  const [createOpen, setCreateOpen] = useState(false);
  const [editTarget, setEditTarget] = useState(null);
  const [payTarget, setPayTarget] = useState(null);
  const [voidTarget, setVoidTarget] = useState(null);
  const [detailTarget, setDetailTarget] = useState(null);
  const [saving, setSaving] = useState(false);

  const load = async () => {
    setLoading(true);
    const [purchaseRes, partsRes] = await Promise.all([
      supabase.from('supplier_purchase_balances').select('*').order('purchase_date', { ascending: false }),
      supabase.from('spareparts').select('id,name,stock,purchase_price,is_active').order('name'),
    ]);
    if (purchaseRes.error) toast.error('Gagal memuat pengadaan: ' + purchaseRes.error.message);
    else setRows(purchaseRes.data || []);
    if (partsRes.error) toast.error('Gagal memuat sparepart: ' + partsRes.error.message);
    else setParts(partsRes.data || []);
    setLoading(false);
  };
  useEffect(() => { load(); }, []);

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    return rows.filter((r) => !q || r.supplier_name?.toLowerCase().includes(q));
  }, [rows, search]);
  const totalDebt = rows.reduce((sum, r) => sum + Number(r.outstanding_amount || 0), 0);

  const submitPurchase = async (form) => {
    setSaving(true);
    const { error } = await supabase.rpc('create_supplier_purchase_with_payment', {
      p_supplier_name: form.supplier_name.trim(),
      p_purchase_date: form.purchase_date,
      p_payment_terms: form.payment_terms,
      p_notes: form.notes.trim() || null,
      p_items: form.items.map((i) => ({
        sparepart_id: i.sparepart_id,
        quantity: Number(i.quantity),
        unit_cost: Number(i.unit_cost),
      })),
      p_initial_payment: form.payment_terms === 'cash' ? Number(form.initial_payment) : 0,
      p_payment_method: form.payment_terms === 'cash' ? form.payment_method : null,
      p_payment_notes: form.payment_terms === 'cash' ? 'Pembayaran awal saat pengadaan' : null,
    });

    setSaving(false);
    if (error) {
      toast.error('Pengadaan gagal: ' + error.message);
      return;
    }

    toast.success('Pengadaan sparepart berhasil dicatat');
    setCreateOpen(false);
    await load();
  };


  const submitEditPurchase = async (form) => {
    if (!editTarget) return;
    setSaving(true);
    const { error } = await supabase.rpc('update_supplier_purchase', {
      p_purchase_id: editTarget.id,
      p_supplier_name: form.supplier_name.trim(),
      p_purchase_date: form.purchase_date,
      p_payment_terms: form.payment_terms,
      p_notes: form.notes.trim() || null,
      p_items: form.items.map((i) => ({
        sparepart_id: i.sparepart_id,
        quantity: Number(i.quantity),
        unit_cost: Number(i.unit_cost),
      })),
    });
    setSaving(false);
    if (error) { toast.error('Perubahan pengadaan gagal: ' + error.message); return; }
    toast.success('Pengadaan berhasil diperbarui');
    setEditTarget(null);
    await load();
  };

  const submitVoid = async (reason) => {
    if (!voidTarget) return;
    setSaving(true);
    const { error } = await supabase.rpc('void_supplier_purchase', {
      p_purchase_id: voidTarget.id,
      p_reason: reason.trim(),
    });
    setSaving(false);
    if (error) { toast.error('Pembatalan gagal: ' + error.message); return; }
    toast.success('Pengadaan dibatalkan dan stok dikoreksi');
    setVoidTarget(null);
    await load();
  };

  const submitPayment = async (form) => {
    setSaving(true);
    const { error } = await supabase.rpc('record_supplier_payment', {
      p_purchase_id: payTarget.id,
      p_amount: Number(form.amount),
      p_payment_date: form.payment_date,
      p_payment_method: form.payment_method,
      p_notes: form.notes.trim() || null,
    });
    setSaving(false);
    if (error) { toast.error('Pembayaran gagal: ' + error.message); return; }
    toast.success('Pembayaran hutang berhasil dicatat');
    setPayTarget(null);
    await load();
  };

  return <div>
    <div className="page-header flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 mb-6">
      <div><h1 className="text-2xl sm:text-[28px] font-bold tracking-tight text-slate-900 dark:text-white">Pengadaan Sparepart</h1>
        <p className="text-sm text-slate-500 mt-1">Penerimaan stok, pengadaan tunai/kredit, dan pembayaran supplier.</p></div>
      <button onClick={() => setCreateOpen(true)} className="flex items-center justify-center gap-2 rounded-lg bg-brand-600 px-3 py-2 text-sm font-medium text-white hover:bg-brand-700"><Plus size={16}/> Catat Pengadaan</button>
    </div>
    <div className="grid sm:grid-cols-3 gap-3 mb-5">
      <Summary label="Total Pengadaan" amount={rows.filter(r=>r.status === 'posted').reduce((s,r)=>s+Number(r.total_amount||0),0)} icon={Package}/>
      <Summary label="Sudah Dibayar" amount={rows.reduce((s,r)=>s+Number(r.paid_amount||0),0)} icon={Wallet}/>
      <Summary label="Hutang Supplier" amount={totalDebt} icon={CreditCard}/>
    </div>
    <div className="app-panel">
      <div className="border-b border-slate-100 dark:border-slate-800 p-4"><SearchInput value={search} onChange={setSearch} placeholder="Cari nama supplier..."/></div>
      {loading ? <div className="p-8 text-center text-sm text-slate-500">Memuat pengadaan...</div> : filtered.length === 0 ? <div className="p-8 text-center text-sm text-slate-500">Belum ada pengadaan sparepart.</div> :
      <div className="divide-y divide-slate-100 dark:divide-slate-800">{filtered.map((r)=><div key={r.id} className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 p-4">
        <div><p className="font-semibold text-slate-800 dark:text-slate-100">{r.supplier_name}</p><p className="text-xs text-slate-500 mt-1">{formatDateShort(r.purchase_date)} · {r.payment_terms === 'cash' ? 'Tunai' : 'Kredit'} · {r.status === 'void' ? 'Dibatalkan' : 'Aktif'}</p>
          <div className="mt-2 flex flex-wrap gap-x-4 gap-y-1 text-xs"><span>Total: <b>{formatRupiah(r.total_amount)}</b></span><span>Dibayar: <b>{formatRupiah(r.paid_amount)}</b></span><span className={Number(r.outstanding_amount)>0?'text-amber-600':'text-emerald-600'}>Sisa: <b>{formatRupiah(r.outstanding_amount)}</b></span></div></div>
        <div className="flex flex-wrap items-center gap-2">
          <button onClick={()=>setDetailTarget(r)} className="inline-flex items-center gap-1 rounded-lg bg-slate-100 px-3 py-2 text-xs font-semibold text-slate-700 hover:bg-slate-200 dark:bg-slate-800 dark:text-slate-200"><Eye size={14}/> Detail</button>

          {r.status === 'posted' && <button onClick={()=>setEditTarget(r)} className="inline-flex items-center gap-1 rounded-lg bg-amber-50 px-3 py-2 text-xs font-semibold text-amber-700 hover:bg-amber-100 dark:bg-amber-950/40 dark:text-amber-300"><Pencil size={13}/> Edit</button>}
          {r.status === 'posted' && Number(r.outstanding_amount)>0 && <button onClick={()=>setPayTarget(r)} className="rounded-lg bg-brand-50 px-3 py-2 text-xs font-semibold text-brand-700 hover:bg-brand-100 dark:bg-brand-950/50 dark:text-brand-300">Bayar Hutang</button>}
          {r.status === 'posted' && Number(r.paid_amount || 0) === 0 && <button onClick={()=>setVoidTarget(r)} className="rounded-lg bg-rose-50 px-3 py-2 text-xs font-semibold text-rose-700 hover:bg-rose-100 dark:bg-rose-950/40 dark:text-rose-300">Batalkan</button>}
        </div>
      </div>)}</div>}
    </div>
    {createOpen && <PurchaseForm parts={parts} onClose={()=>setCreateOpen(false)} onSubmit={submitPurchase} saving={saving}/>}
    {editTarget && <PurchaseForm key={editTarget.id} parts={parts} purchase={editTarget} onClose={()=>setEditTarget(null)} onSubmit={submitEditPurchase} saving={saving}/>} 
    {payTarget && <SupplierPaymentForm purchase={payTarget} onClose={()=>setPayTarget(null)} onSubmit={submitPayment} saving={saving}/>}
    {voidTarget && <VoidPurchaseForm purchase={voidTarget} onClose={()=>setVoidTarget(null)} onSubmit={submitVoid} saving={saving}/>}
    {detailTarget && <PurchaseDetail purchase={detailTarget} onClose={()=>setDetailTarget(null)}/>} 
  </div>;
}

function Summary({label,amount,icon:Icon}) { return <div className="app-panel p-4"><div className="flex items-center gap-2 text-xs text-slate-500"><Icon size={15}/>{label}</div><p className="mt-2 text-xl font-bold text-slate-900 dark:text-white">{formatRupiah(amount)}</p></div>; }

function PurchaseForm({parts,onClose,onSubmit,saving,purchase=null}) {
  const [supplier_name,setSupplier]=useState('');
  const [purchase_date,setDate]=useState(today());
  const [payment_terms,setTerms]=useState('cash');
  const [payment_method,setMethod]=useState('Transfer');
  const [initial_payment,setInitial]=useState(0);
  const [notes,setNotes]=useState('');
  const [items,setItems]=useState([{sparepart_id:'',quantity:1,unit_cost:0}]);

  const [loadingExisting,setLoadingExisting]=useState(Boolean(purchase));
  useEffect(()=>{
    if(!purchase)return;
    let active=true;
    const loadExisting=async()=>{
      const {data,error}=await supabase.from('supplier_purchase_items').select('sparepart_id,quantity,unit_cost').eq('purchase_id',purchase.id);
      if(!active)return;
      if(error){onClose();return;}
      setSupplier(purchase.supplier_name||'');
      setDate(purchase.purchase_date||today());
      setTerms(purchase.payment_terms||'credit');
      setNotes(purchase.notes||'');
      setItems((data||[]).map(item=>({sparepart_id:item.sparepart_id,quantity:item.quantity,unit_cost:Number(item.unit_cost)})));
      setLoadingExisting(false);
    };
    loadExisting();
    return ()=>{active=false;};
  },[purchase?.id]);
  const total=items.reduce((s,i)=>s+(Number(i.quantity)||0)*(Number(i.unit_cost)||0),0);
  const update=(idx,key,value)=>setItems(a=>a.map((it,i)=>i===idx?{...it,[key]:value}:it));
  const submit=(e)=>{e.preventDefault();if(!supplier_name.trim()||items.some(i=>!i.sparepart_id||Number(i.quantity)<=0||Number(i.unit_cost)<0)){return;}onSubmit({supplier_name,purchase_date,payment_terms,payment_method,initial_payment:payment_terms==='cash'?total:0,notes,items});};
  return <Modal open onClose={onClose} title={purchase?"Edit Pengadaan Sparepart":"Catat Pengadaan Sparepart"} size="xl" footer={<div className="flex justify-end gap-2"><button onClick={onClose} className="rounded-lg bg-slate-100 px-4 py-2 text-sm dark:bg-slate-800">Batal</button><button onClick={submit} disabled={saving||loadingExisting} className="rounded-lg bg-brand-600 px-4 py-2 text-sm text-white disabled:opacity-60">{loadingExisting?"Memuat...":saving?"Menyimpan...":purchase?"Simpan Perubahan":"Simpan Pengadaan"}</button></div>}>
    <form onSubmit={submit} className="grid sm:grid-cols-2 gap-x-4">
      {purchase && <div className="sm:col-span-2 mb-2 rounded-lg bg-amber-50 p-3 text-xs text-amber-800 dark:bg-amber-950/30 dark:text-amber-200">Riwayat pembayaran tidak diubah. Total tunai harus tetap sama dengan pembayaran yang sudah tercatat; total kredit tidak boleh lebih kecil dari jumlah yang sudah dibayar.</div>}
      <Field label="Supplier" required><TextInput value={supplier_name} onChange={e=>setSupplier(e.target.value)} placeholder="Nama supplier"/></Field>
      <Field label="Tanggal Pengadaan" required><TextInput type="date" value={purchase_date} onChange={e=>setDate(e.target.value)}/></Field>
      <Field label="Sumber Pembayaran" required><Select value={payment_terms} onChange={e=>setTerms(e.target.value)}><option value="cash">Tunai (langsung dibayar)</option><option value="credit">Kredit (hutang supplier)</option></Select></Field>
      {payment_terms==='cash' && <Field label="Metode Pembayaran"><Select value={payment_method} onChange={e=>setMethod(e.target.value)}><option>Transfer</option><option>Tunai</option><option>Debit</option></Select></Field>}
      <div className="sm:col-span-2 mt-2"><p className="mb-2 text-sm font-semibold">Item Pengadaan</p>{items.map((it,idx)=><div key={idx} className="grid grid-cols-12 gap-2 mb-2">
        <div className="col-span-12 sm:col-span-6"><Select value={it.sparepart_id} onChange={e=>{const p=parts.find(x=>x.id===e.target.value);update(idx,'sparepart_id',e.target.value);if(p)update(idx,'unit_cost',p.purchase_price||0);}}><option value="">Pilih sparepart</option>{parts.filter(p=>p.is_active !== false || p.id === it.sparepart_id).map(p=><option key={p.id} value={p.id} disabled={p.is_active === false}>{p.name}{p.is_active === false ? ' — Nonaktif (historis)' : ` · stok ${p.stock}`}</option>)}</Select></div>
        <div className="col-span-4 sm:col-span-2"><TextInput type="number" min="1" value={it.quantity} onChange={e=>update(idx,'quantity',e.target.value)} placeholder="Qty"/></div>
        <div className="col-span-6 sm:col-span-3"><TextInput value={toRupiahInput(it.unit_cost)} onChange={e=>update(idx,'unit_cost',parseRupiahInput(e.target.value))} placeholder="Harga pokok"/></div>
        <div className="col-span-2 sm:col-span-1 flex items-center justify-between gap-1 text-xs">{formatRupiah((Number(it.quantity)||0)*(Number(it.unit_cost)||0))}<button type="button" disabled={items.length===1} onClick={()=>setItems(a=>a.filter((_,i)=>i!==idx))} aria-label={`Hapus item ${idx+1}`} title="Hapus item" className="rounded-md p-1 text-rose-600 hover:bg-rose-50 disabled:cursor-not-allowed disabled:opacity-30"><Trash2 size={15}/></button></div>
      </div>)}<button type="button" onClick={()=>setItems(a=>[...a,{sparepart_id:'',quantity:1,unit_cost:0}])} className="text-xs font-semibold text-brand-600">+ Tambah item</button></div>
      <Field label="Catatan"><TextArea value={notes} onChange={e=>setNotes(e.target.value)} placeholder="Nomor nota atau catatan"/></Field>
      <div className="flex items-end justify-end pb-4"><div className="text-right"><p className="text-xs text-slate-500">Total Pengadaan</p><p className="text-lg font-bold">{formatRupiah(total)}</p></div></div>
    </form>
  </Modal>;
}

function SupplierPaymentForm({purchase,onClose,onSubmit,saving}) {
  const [amount,setAmount]=useState(Number(purchase.outstanding_amount));
  const [payment_date,setDate]=useState(today());
  const [payment_method,setMethod]=useState('Transfer');
  const [notes,setNotes]=useState('');
  return <Modal open onClose={onClose} title="Pembayaran Hutang Supplier" size="md" footer={<div className="flex justify-end gap-2"><button onClick={onClose} className="rounded-lg bg-slate-100 px-4 py-2 text-sm dark:bg-slate-800">Batal</button><button disabled={saving} onClick={()=>onSubmit({amount,payment_date,payment_method,notes})} className="rounded-lg bg-brand-600 px-4 py-2 text-sm text-white disabled:opacity-60">{saving?'Menyimpan...':'Catat Pembayaran'}</button></div>}>
    <div className="mb-3 rounded-lg bg-slate-50 p-3 text-sm dark:bg-slate-800"><p className="font-semibold">{purchase.supplier_name}</p><p className="mt-1 text-xs text-slate-500">Sisa hutang {formatRupiah(purchase.outstanding_amount)}</p></div>
    <Field label="Jumlah Pembayaran (Rp)" required><TextInput value={toRupiahInput(amount)} onChange={e=>setAmount(parseRupiahInput(e.target.value))}/></Field>
    <Field label="Tanggal Pembayaran" required><TextInput type="date" value={payment_date} onChange={e=>setDate(e.target.value)}/></Field>
    <Field label="Metode Pembayaran"><Select value={payment_method} onChange={e=>setMethod(e.target.value)}><option>Transfer</option><option>Tunai</option><option>Debit</option></Select></Field>
    <Field label="Catatan"><TextArea value={notes} onChange={e=>setNotes(e.target.value)}/></Field>
  </Modal>;
}


function VoidPurchaseForm({purchase,onClose,onSubmit,saving}) {
  const [reason,setReason]=useState('');
  return <Modal open onClose={onClose} title="Batalkan Pengadaan" size="md" footer={<div className="flex justify-end gap-2"><button onClick={onClose} className="rounded-lg bg-slate-100 px-4 py-2 text-sm dark:bg-slate-800">Kembali</button><button disabled={saving || !reason.trim()} onClick={()=>onSubmit(reason)} className="rounded-lg bg-rose-600 px-4 py-2 text-sm text-white disabled:opacity-60">{saving?'Memproses...':'Konfirmasi Pembatalan'}</button></div>}>
    <div className="mb-3 rounded-lg bg-amber-50 p-3 text-sm text-amber-800 dark:bg-amber-950/30 dark:text-amber-200">Stok akan dikurangi kembali. Pembatalan hanya tersedia jika belum ada pembayaran dan stok masih mencukupi. Riwayat pengadaan tetap disimpan.</div>
    <p className="mb-3 text-sm font-semibold">{purchase.supplier_name} · {formatRupiah(purchase.total_amount)}</p>
    <Field label="Alasan Pembatalan" required><TextArea value={reason} onChange={e=>setReason(e.target.value)} placeholder="Contoh: barang salah pesan atau transaksi dibatalkan supplier"/></Field>
  </Modal>;
}


function PurchaseDetail({purchase,onClose}) {
  const [items,setItems]=useState([]);
  const [payments,setPayments]=useState([]);
  const [loading,setLoading]=useState(true);
  const [error,setError]=useState('');
  useEffect(()=>{
    let active=true;
    const loadDetail=async()=>{
      setLoading(true);
      const [itemRes,paymentRes]=await Promise.all([
        supabase.from('supplier_purchase_items').select('id,sparepart_name,quantity,unit_cost').eq('purchase_id',purchase.id),
        supabase.from('supplier_payments').select('id,amount,payment_date,payment_method,notes').eq('purchase_id',purchase.id).order('payment_date',{ascending:true}),
      ]);
      if(!active)return;
      if(itemRes.error||paymentRes.error)setError(itemRes.error?.message||paymentRes.error?.message||'Gagal memuat detail');
      else {setItems(itemRes.data||[]);setPayments(paymentRes.data||[]);}
      setLoading(false);
    };
    loadDetail();
    return ()=>{active=false;};
  },[purchase.id]);
  return <Modal open onClose={onClose} title="Detail Pengadaan Sparepart" size="xl">
    <div className="mb-4 grid gap-3 sm:grid-cols-2">
      <div className="rounded-lg bg-slate-50 p-3 text-sm dark:bg-slate-800"><p className="font-semibold">{purchase.supplier_name}</p><p className="mt-1 text-xs text-slate-500">{formatDateShort(purchase.purchase_date)} · {purchase.payment_terms==='cash'?'Tunai':'Kredit'} · {purchase.status==='void'?'Dibatalkan':'Aktif'}</p></div>
      <div className="rounded-lg bg-slate-50 p-3 text-sm dark:bg-slate-800"><p>Total <b>{formatRupiah(purchase.total_amount)}</b></p><p className="mt-1">Dibayar <b>{formatRupiah(purchase.paid_amount)}</b></p><p className="mt-1">Sisa <b>{formatRupiah(purchase.outstanding_amount)}</b></p></div>
    </div>
    {loading?<p className="py-8 text-center text-sm text-slate-500">Memuat detail...</p>:error?<p className="rounded-lg bg-rose-50 p-3 text-sm text-rose-700">{error}</p>:<>
      <h3 className="mb-2 text-sm font-semibold">Item Pengadaan</h3>
      <div className="overflow-x-auto rounded-lg border border-slate-200 dark:border-slate-700">
        <table className="w-full min-w-[520px] text-sm"><thead className="bg-slate-50 text-left dark:bg-slate-800"><tr><th className="p-3">Sparepart</th><th className="p-3 text-right">Qty</th><th className="p-3 text-right">Harga Satuan</th><th className="p-3 text-right">Subtotal</th></tr></thead>
          <tbody>{items.map(item=><tr key={item.id} className="border-t border-slate-100 dark:border-slate-800"><td className="p-3">{item.sparepart_name}</td><td className="p-3 text-right">{item.quantity}</td><td className="p-3 text-right">{formatRupiah(item.unit_cost)}</td><td className="p-3 text-right font-medium">{formatRupiah(Number(item.quantity)*Number(item.unit_cost))}</td></tr>)}</tbody>
        </table>
      </div>
      <h3 className="mb-2 mt-5 text-sm font-semibold">Riwayat Pembayaran</h3>
      {payments.length===0?<p className="rounded-lg bg-slate-50 p-3 text-sm text-slate-500 dark:bg-slate-800">Belum ada pembayaran tercatat.</p>:<div className="space-y-2">{payments.map(payment=><div key={payment.id} className="flex flex-wrap justify-between gap-2 rounded-lg border border-slate-100 p-3 text-sm dark:border-slate-800"><div><p className="font-medium">{formatDateShort(payment.payment_date)} · {payment.payment_method}</p>{payment.notes&&<p className="mt-1 text-xs text-slate-500">{payment.notes}</p>}</div><b>{formatRupiah(payment.amount)}</b></div>)}</div>}
    </>}
  </Modal>;
}
