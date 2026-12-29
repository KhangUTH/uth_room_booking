import { useState } from "react";
import AdminRecordsPage from "../../../components/AdminRecords/AdminRecordsPage.jsx";
import useAdminRecords from "../../../hooks/useAdminRecords.js";

export default function ManagerUser() {
    const [page, setPage] = useState(1);
    const admins = useAdminRecords("profiles", { page, search: "", filter: "admin", skipReferences: true });
    return <AdminRecordsPage table="profiles" admins={{ ...admins, page, setPage }} />;
}
