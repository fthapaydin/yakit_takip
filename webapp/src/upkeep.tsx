import { useState } from 'react';
import { api } from './api';
import { core, fmt, searchKey, tr, UserError, type Expense, type Reminder } from './core';
import { Shares } from './charts';
import { ExpenseForm, ReminderForm } from './forms';
import { ReminderHead } from './overview';
import { useStore } from './store';
import { Board, CATEGORY_ICONS, Confirm, Empty, Expand, Icon, IconTile, Line, Section, ServerPhoto, Tabs } from './ui';

export function Upkeep() {
  const { vehicle, view, data, refresh, toast } = useStore();
  const [tab, setTab] = useState<'reminders' | 'expenses'>('reminders');
  const [adding, setAdding] = useState<string | null>(null);
  const [form, setForm] = useState<{ expense?: Expense } | null>(null);
  const [removing, setRemoving] = useState<Reminder | Expense | null>(null);
  const { currentKm, reminders, expenses, summary, shares } = view!;

  const complete = async (r: Reminder) => {
    const row = data!.reminders.find((x) => x.id === r.id)!;
    try {
      await api('PUT', `/reminders/${r.id}`, core<object>('advance', { reminder: row, currentKm }));
      await refresh();
      if (r.intervalKm || r.intervalMonths) toast(tr('Sonraki dönem için yeniden kuruldu.'));
    } catch (e) { toast(e instanceof UserError ? e.message : tr('İşlem tamamlanamadı. Tekrar deneyin.')); }
  };
  const reminderRow = (r: Reminder) => {
    return (
      <Expand key={r.id} header={<ReminderHead reminder={r} />}>
        {r.targetKm !== null && <Line dense label={tr('Hedef km')} value={fmt.km(r.targetKm)} />}
        {r.targetDate && <Line dense label={tr('Tarih')} value={fmt.date(r.targetDate)} />}
        <div className="actions">{!r.isCompleted && <button type="button" className="link" onClick={() => void complete(r)}>{tr('Tamamlandı')}</button>}<button type="button" className="link danger" onClick={() => setRemoving(r)}>{tr('Sil')}</button></div>
      </Expand>
    );
  };
  const active = reminders.filter((r) => !r.isCompleted), done = reminders.filter((r) => r.isCompleted);
  const templates = [[tr('Yağ ve filtre'), 'periodic_service'], [tr('Muayene'), 'tuvturk_inspection'], [tr('Trafik sigortası'), 'traffic_insurance'], [tr('Kasko'), 'kasko'], ['MTV', 'mtv'], [tr('Başka bir şey'), 'custom']];
  /** Henüz kurulmamış hazır hatırlatıcılar. */
  const missing = templates.filter(([, code]) => code !== 'custom' && !reminders.some((r) => r.type === code));
  const isExpense = removing && 'amount' in removing;
  return (
    <>
      <Tabs kind="page" value={tab} onChange={setTab} options={[['reminders', tr('Hatırlatıcılar')], ['expenses', tr('Giderler')]]} />
      {tab === 'reminders' ? (reminders.length === 0
        ? <Section title={tr('Neyi hatırlatalım?')}>{templates.map(([label, code]) => <Line key={code} icon={CATEGORY_ICONS[code] ?? 'bell'} label={label} onClick={() => setAdding(code)} />)}</Section>
        : <>
            <div className="inset"><button type="button" className="primary" onClick={() => setAdding('periodic_service')}><Icon name="plus" />{tr('Hatırlatıcı ekle')}</button></div>
            <Board
              left={active.length > 0 && <Section title={tr('Yaklaşan işler')}>{active.map(reminderRow)}</Section>}
              right={<>
                {done.length > 0 && <Section title={tr('Tamamlananlar')}>{done.map(reminderRow)}</Section>}
                {missing.length > 0 && <Section title={tr('Bunları da ekleyin')}>{missing.map(([label, code]) => <Line key={code} icon={CATEGORY_ICONS[code]} label={label} onClick={() => setAdding(code)} />)}</Section>}
              </>}
            />
          </>
      ) : expenses.length === 0 ? <Empty icon="receipt" title={tr('Gider yok')} action={[tr('Gider ekle'), () => setForm({})]} /> : (
        <>
          <div className="inset"><button type="button" className="primary" onClick={() => setForm({})}><Icon name="plus" />{tr('Gider ekle')}</button></div>
          <Board right={<Section title={tr('Dağılım')}><Shares rows={shares.filter((x) => x.category)} total={summary.expenseCost} /></Section>} left={<Section title={tr('Toplam')} trailing={fmt.money(summary.expenseCost)}>
            {expenses.map((e) => (
              <Expand key={e.id} header={<><IconTile name={CATEGORY_ICONS[e.category] ?? 'dots'} /><span className="grow"><span>{e.displayTitle}</span><small>{[fmt.shortDate(e.recordedAt), e.notes?.trim() || (searchKey(e.displayTitle) !== searchKey(e.categoryLabel) ? e.categoryLabel : null)].filter(Boolean).join(', ')}</small></span><span className="value"><b>{fmt.money(e.amount)}</b></span></>}>
                <Line dense label={tr('Tarih')} value={fmt.date(e.recordedAt)} />
                <Line dense label={tr('Kategori')} value={e.categoryLabel} />
                {e.odometerKm !== null && <Line dense label={tr('Sayaç')} value={fmt.km(e.odometerKm)} />}
                {e.notes?.trim() && <Line dense label={tr('Not')} value={e.notes.trim()} />}
                {e.hasPhoto && <ServerPhoto kind="expenses" id={e.id} alt={tr('Fiş veya sayaç fotoğrafı')} />}
                <div className="actions"><button type="button" className="link" onClick={() => setForm({ expense: e })}>{tr('Düzenle')}</button><button type="button" className="link danger" onClick={() => setRemoving(e)}>{tr('Sil')}</button></div>
              </Expand>
            ))}
          </Section>} />
        </>
      )}
      {adding && <ReminderForm vehicle={vehicle!} currentKm={currentKm} initial={adding} onClose={() => setAdding(null)} />}
      {form && <ExpenseForm vehicle={vehicle!} currentKm={currentKm} expense={form.expense} onClose={() => setForm(null)} />}
      {removing && (
        <Confirm title={isExpense ? tr('Gideri sil') : tr('Hatırlatıcıyı sil')} confirm={tr('Sil')} onClose={() => setRemoving(null)}
          text={isExpense ? tr('{0}, {1}. Geri alınamaz.', [removing.displayTitle, fmt.money((removing as Expense).amount)]) : tr('{0} silinsin mi?', [removing.displayTitle])}
          onConfirm={async () => { await api('DELETE', `/${isExpense ? 'expenses' : 'reminders'}/${removing.id}`); await refresh(); }} />
      )}
    </>
  );
}
