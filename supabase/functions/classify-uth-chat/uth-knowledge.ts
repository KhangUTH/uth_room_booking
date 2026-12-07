import { catalogSource, summarizeCatalog, catalogYear, uthMajors } from "./uth-programs-2026.ts";

// Curated public facts. Update these entries when UTH publishes a new source.
const documents = [
  {
    id: "campuses",
    title: "Thông tin tuyển sinh UTH 2024 – Địa chỉ các cơ sở",
    url: "https://tuyensinh.ut.edu.vn/wp-content/uploads/2024/07/THONG-TIN-TUYEN-SINH_UTH.pdf",
    keywords: "cơ sở trụ sở địa chỉ địa điểm học giảng đường võ oanh trần não tô ký vũng tàu long đức",
    facts: "Bản công bố năm 2024 liệt kê 5 cơ sở: 1 tại số 2 Võ Oanh (trụ sở chính); 2 tại số 10 đường số 12, khu vực Trần Não; 3 tại số 70 Tô Ký; 4 tại số 17A đường 3 Tháng 2, khu vực Vũng Tàu; 5 tại khu vực Long Đức, Long Thành, Đồng Nai.",
  },
  {
    id: "leadership",
    title: "Tin UTH ngày 19/11/2026 – Lễ đặt tên giảng đường",
    url: "https://tuyensinh.ut.edu.vn/uth-dat-ten-giang-duong-vinh-danh-pgs-ts-dong-van-huong/",
    keywords: "hiệu trưởng ban giám hiệu lãnh đạo người đứng đầu nguyễn xuân phương đồng văn hướng giảng đường",
    facts: "Tin của UTH đăng ngày 19/11/2026 nêu PGS.TS. Nguyễn Xuân Phương là Hiệu trưởng. Giảng đường Đồng Văn Hướng được đặt tên tại số 70 Tô Ký để vinh danh NGƯT.PGS.TS. Đồng Văn Hướng. Tin này không liệt kê toàn bộ ban giám hiệu.",
  },
  {
    id: "admissions2026",
    title: "Thông báo điểm chuẩn đại học chính quy UTH năm 2026",
    url: "https://tuyensinh.ut.edu.vn/thong-bao-diem-chuan-trung-tuyen-dai-hoc-chinh-quy-tai-uth-nam-2026/",
    keywords: "tuyển sinh công nghệ thông tin cntt chương trình tiên tiến tiếng anh chuyên ngành khoa học dữ liệu ai smart logistics ô tô số truyền thông số",
    facts: "Công bố chính quy năm 2026 liệt kê ngành Công nghệ thông tin với chương trình tiên tiến và chương trình hoàn toàn bằng tiếng Anh. Hướng của chương trình tiên tiến gồm Công nghệ thông tin, Khoa học dữ liệu và AI, Smart Logistics, Công nghệ ô tô số, Truyền thông số và Đổi mới sáng tạo. UTHUIT05E là mã xét tuyển chương trình Công nghệ thông tin hoàn toàn bằng tiếng Anh trong công bố này.",
  },
  {
    id: "curriculum",
    ...catalogSource(),
    keywords: "chương trình khung đào tạo đề cương môn học học phần khóa danh sách ngành chuyên ngành chuẩn tiên tiến tín chỉ",
    facts: "Kho hiện chưa có dữ liệu từng môn học hoặc số tín chỉ.",
  },
  {
    id: "contacts",
    title: "Trang liên hệ chính thức của UTH",
    url: "https://erp.ut.edu.vn/contactus",
    keywords: "liên hệ hotline gọi điện thoại tuyển sinh phòng đào tạo văn thư",
    facts: "Trang liên hệ UTH công bố số Tuyển sinh 028 3512 8986, Phòng Đào tạo 028 3899 2862 và Văn thư 028 3899 1373.",
  },
];

export function normalized(text: string) {
  return (text.toLowerCase().normalize("NFD").replace(/\p{M}/gu, "")
    .replaceAll("đ", "d").match(/[a-z0-9]+/g) ?? []).join(" ");
}

function tokens(text: string) {
  return new Set(normalized(text).split(" ").filter(Boolean));
}

export function retrieveUthDocuments(question: string, majors = uthMajors, year = catalogYear) {
  const words = tokens(question);
  const normalizedQuestion = ` ${normalized(question).replace(/\bcntt\b/g, "cong nghe thong tin")} `;
  const majorDocuments = majors.flatMap((major, index) => {
    const names = [major.name, ...major.specializations];
    if (!names.some((name) => normalizedQuestion.includes(` ${normalized(name)} `))) return [];
    const facts = `Khóa ${year}, ngành ${major.name}. Chuyên ngành trong nhóm chương trình chuẩn/tiên tiến: ${major.specializations.join("; ")}.`
      + (major.englishSpecialization ? ` Chương trình hoàn toàn bằng tiếng Anh: ${major.englishSpecialization}.` : "");
    return [{ ...catalogSource(year), id: `major-${index}`, keywords: names.join(" "), facts }];
  });
  return [...majorDocuments, ...documents.map((document) => ({
    document,
    score: [...tokens(document.title + " " + document.keywords)]
      .filter((word) => words.has(word)).length,
  })).filter(({ score, document }) =>
    (year === catalogYear || document.id !== "admissions2026") &&
    (score >= 2 || (document.id === "curriculum" && words.has("nganh"))))
    .sort((a, b) => b.score - a.score)
    .map(({ document }) => document.id === "curriculum"
      ? { ...document, ...catalogSource(year), facts: summarizeCatalog(majors, year) + " " + document.facts }
      : document)].slice(0, 4);
}
