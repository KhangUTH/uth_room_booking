import { useState } from "react";
import DataDialog from "../../../components/AdminRecords/DataDialog.jsx";
import { supabase } from "../../../lib/supabase.js";
import useAdminQuery from "./useAdminQuery.js";

const defaultMinimum = 10;

async function readMinimum(signal) {
  const { data, error } = await supabase.from("booking_settings")
    .select("minimum_students").eq("singleton", true).abortSignal(signal).single();
  if (error) throw error;
  return data.minimum_students;
}

export default function StudentMinimumDialog({ onClose, onSaved }) {
  const { data: current, loading, error, reload } = useAdminQuery(readMinimum, 0, []);
  const [draft, setDraft] = useState(null);
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  const count = draft ?? current;

  function refresh() {
    setDraft(null);
    setFailed(false);
    reload();
  }

  async function save(event) {
    event.preventDefault();
    setBusy(true);
    try {
      const result = await supabase.from("booking_settings")
        .update({ minimum_students: count }).eq("singleton", true)
        .eq("minimum_students", current).select("minimum_students").single();
      if (result.error) throw result.error;
      onSaved(result.data.minimum_students);
    } catch {
      setFailed(true);
      setBusy(false);
    }
  }

  return <DataDialog title="Điều kiện đặt phòng sinh viên" busy={busy} onClose={onClose}>
    <form className="pv-dialog-body" onSubmit={save}>
      {loading && <p role="status">Đang tải điều kiện…</p>}
      {(error || failed) && <div className="data-error" role="alert">
        {failed ? "Chưa xác nhận được thay đổi. Hãy tải lại để kiểm tra." : "Không tải được điều kiện đặt phòng."}
        <button type="button" onClick={refresh}>Tải lại</button>
      </div>}
      {current != null && <>
        <div className="form-group">
          <label htmlFor="student-minimum">Số sinh viên tối thiểu mỗi nhóm <strong>{count} người</strong></label>
          <input id="student-minimum" type="range" min="1" max={Math.max(defaultMinimum, current)}
            value={count} disabled={busy || failed} onChange={(event) => setDraft(event.target.valueAsNumber)} />
          <p>Hiện tại là {current} người. Sau khi lưu, mức mới áp dụng cho sinh viên đặt phòng trên toàn hệ thống đến khi bạn đổi lại.</p>
        </div>
        <div className="pv-dialog-actions">
          <button type="button" className="pv-button" disabled={busy || failed || count === defaultMinimum}
            onClick={() => setDraft(defaultMinimum)}>Đặt lại {defaultMinimum} người</button>
          <button type="submit" className="pv-button pv-button-primary" disabled={busy || failed || count === current}>
            {busy ? "Đang lưu…" : "Lưu thay đổi"}
          </button>
        </div>
      </>}
    </form>
  </DataDialog>;
}
