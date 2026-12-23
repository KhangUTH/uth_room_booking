import { catalogSource, summarizeCatalog, catalogYear, uthMajors, type UthMajor } from "./uth-programs-2026.ts";

type UthDocument = { id: string; title: string; url: string; keywords: string; facts: string; year?: number; signals?: string[] };

// Curated public facts. Update these entries when UTH publishes a new source.
const documents: UthDocument[] = [
  {
    id: "campuses",
    signals: ["cơ sở", "địa chỉ", "trụ sở", "địa điểm học"],
    title: "Thông tin tuyển sinh UTH 2024 – Địa chỉ các cơ sở",
    url: "https://tuyensinh.ut.edu.vn/wp-content/uploads/2024/07/THONG-TIN-TUYEN-SINH_UTH.pdf",
    keywords: "cơ sở trụ sở địa chỉ địa điểm học giảng đường võ oanh trần não tô ký vũng tàu long đức",
    facts: "Bản công bố năm 2024 liệt kê 5 cơ sở: 1 tại số 2 Võ Oanh (trụ sở chính); 2 tại số 10 đường số 12, khu vực Trần Não; 3 tại số 70 Tô Ký; 4 tại số 17A đường 3 Tháng 2, khu vực Vũng Tàu; 5 tại khu vực Long Đức, Long Thành, Đồng Nai.",
  },
  {
    id: "leadership",
    signals: ["hiệu trưởng", "ban giám hiệu", "giảng đường"],
    title: "Tin UTH ngày 19/11/2026 – Lễ đặt tên giảng đường",
    url: "https://tuyensinh.ut.edu.vn/uth-dat-ten-giang-duong-vinh-danh-pgs-ts-dong-van-huong/",
    keywords: "hiệu trưởng ban giám hiệu lãnh đạo người đứng đầu nguyễn xuân phương đồng văn hướng giảng đường",
    facts: "Tin của UTH đăng ngày 19/11/2026 nêu PGS.TS. Nguyễn Xuân Phương là Hiệu trưởng. Giảng đường Đồng Văn Hướng được đặt tên tại số 70 Tô Ký để vinh danh NGƯT.PGS.TS. Đồng Văn Hướng. Tin này không liệt kê toàn bộ ban giám hiệu.",
  },
  {
    id: "admissions2026",
    year: 2026,
    signals: ["điểm chuẩn", "mã xét tuyển", "tiên tiến", "tuyển sinh"],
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
    signals: ["liên hệ", "điện thoại", "hotline", "văn thư", "phòng đào tạo"],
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

const searchAliases = new Map(Object.entries({
  in4: "thong tin", info: "thong tin", inf: "thong tin",
  mssv: "ma so sinh vien", msv: "ma sinh vien", sv: "sinh vien",
  gv: "giang vien", sdt: "so dien thoai", cntt: "cong nghe thong tin",
  htttql: "he thong thong tin quan ly", httt: "he thong thong tin",
  mis: "he thong thong tin quan ly", khdl: "khoa hoc du lieu",
  mmt: "mang may tinh truyen thong du lieu", qtkd: "quan tri kinh doanh",
  lscm: "logistics va quan ly chuoi cung ung", nna: "ngon ngu anh",
  tdh: "ky thuat dieu khien va tu dong hoa", dtvt: "ky thuat dien tu vien thong",
  khhh: "khoa hoc hang hai", pdt: "phong dao tao",
}));

export function expandSearchTokens(text: string) {
  const words = tokens(text);
  const phrases = new Set<string>();
  for (const token of words) {
    const phrase = searchAliases.get(token);
    if (phrase) phrases.add(phrase);
  }
  for (const phrase of phrases) {
    for (const word of phrase.split(" ")) words.add(word);
  }
  return { words, phrases };
}

function isAiSpecialization(name: string) {
  return /\b(?:ai|tri tue nhan tao)\b/.test(normalized(name));
}

export function aiCatalogAnswer(majors: UthMajor[], year: number) {
  const matches = majors.flatMap((major) => {
    const specializations = major.specializations.filter(isAiSpecialization);
    const english = major.englishSpecialization;
    const englishAi = english && isAiSpecialization(english);
    if (specializations.length === 0 && !englishAi) return [];
    const entries = specializations.map((name) => {
      const alsoEnglish = englishAi && normalized(name) === normalized(english);
      return `chuyên ngành ${name}${alsoEnglish ? " (chuẩn/tiên tiến và hoàn toàn bằng tiếng Anh)" : " (chuẩn/tiên tiến)"}`;
    });
    if (englishAi && !specializations.some((name) => normalized(name) === normalized(english))) {
      entries.push(`chuyên ngành ${english} (chương trình hoàn toàn bằng tiếng Anh)`);
    }
    return [`Ngành ${major.name} — ${entries.join("; ")}`];
  });
  const context = { topic: "universityMajors", catalogYear: year, sources: [catalogSource(year)] };
  if (matches.length === 0) return { intent: "public_insufficient", ...context };
  return {
    intent: "public_knowledge",
    wording: `Khóa ${year}, UTH có ${matches.length} ngành có chuyên ngành liên quan đến AI:\n\n${matches.map((line, index) => `${index + 1}. ${line}`).join("\n")}`,
    ...context,
  };
}

export function retrieveUthDocuments(question: string, majors = uthMajors, year = catalogYear) {
  const query = normalized(question);
  const { words, phrases } = expandSearchTokens(question);
  const contains = (name: string) => phrases.has(normalized(name)) ||
    ` ${query} `.includes(` ${normalized(name)} `);
  const asksAi = /\bAI\b/.test(question) || /\btri tue nhan tao\b/.test(query) ||
    /\b(?:nganh|huong|chuyen nganh|thich|ve|lien quan den) ai\b/.test(query);
  const namedMajors = majors.filter((major) => contains(major.name));
  const matches = majors.flatMap((major, index) => {
    const named = contains(major.name);
    const matchesAi = (name: string) => asksAi && (named || namedMajors.length === 0) && isAiSpecialization(name);
    const specific = major.specializations.filter((name) =>
      normalized(name) !== normalized(major.name) && (contains(name) || matchesAi(name)));
    const englishMatch = major.englishSpecialization &&
      (contains(major.englishSpecialization) || matchesAi(major.englishSpecialization));
    if (!named && specific.length === 0 && !englishMatch) return [];
    const relevant: UthMajor = {
      name: major.name,
      specializations: specific.length > 0 || !named ? specific : major.specializations,
      englishSpecialization: named || englishMatch ? major.englishSpecialization : undefined,
    };
    const score = Math.max(named ? tokens(major.name).size : 0,
      ...specific.map((name) => contains(name) ? tokens(name).size : 1),
      englishMatch ? (contains(major.englishSpecialization!) ? tokens(major.englishSpecialization!).size : 1) : 0);
    return [{ relevant, index, score }];
  }).sort((a, b) => b.score - a.score);
  const asksCount = /\b(?:bao nhieu|may nganh|so luong|tong so)\b/.test(query);
  const asksEnglish = /\b(?:tieng anh|english)\b/.test(query);
  const asksList = /\b(?:tat ca|toan bo|day du) (?:\d+ )?(?:cac )?nganh\b/.test(query) ||
    /\b(?:liet ke|danh sach|ke ten) (?:cac )?nganh(?: dao tao)?(?: dai hoc chinh quy)?(?: cua (?:truong )?uth| (?:truong )?uth)?(?: (?:khoa|nam) 20\d{2})?(?: giup minh| nhe)?$/.test(query);
  const scope = !asksCount && asksList && !asksEnglish && matches.length === 0 ? "list_all"
    : matches.length > 0 ? "search"
    : asksEnglish && !asksCount ? "english" : "count";
  const majorDocuments = matches.map(({ relevant, index }) => ({
    ...catalogSource(year), id: `major-${index}`, keywords: relevant.name,
    facts: `Khóa ${year}, ngành ${relevant.name}.` +
      (relevant.specializations.length ? ` Chuyên ngành trong nhóm chương trình chuẩn/tiên tiến: ${relevant.specializations.join("; ")}.` : "") +
      (relevant.englishSpecialization ? ` Chuyên ngành ${relevant.englishSpecialization} thuộc ngành ${relevant.name}, chương trình hoàn toàn bằng tiếng Anh.` : ""),
  }));
  const catalogQuestion = matches.length > 0 || words.has("nganh") || asksEnglish && /\b(?:chuong trinh|he|dao tao)\b/.test(query);
  const commonDocuments = documents.map((document) => ({
    document,
    score: [...tokens(document.title + " " + document.keywords)]
      .filter((word) => words.has(word)).length +
      3 * (document.signals?.filter(contains).length ?? 0),
  })).filter(({ score, document }) =>
    (document.year === undefined || document.year === year) &&
    (score >= 2 || (document.id === "curriculum" && catalogQuestion)))
    .sort((a, b) => b.score - a.score)
    .map(({ document }) => document.id === "curriculum"
      ? { ...document, ...catalogSource(year), facts: summarizeCatalog(majors, year, scope, matches.map(({ relevant }) => relevant)) + " " + document.facts }
      : document);

  if (majorDocuments.length === 0) return commonDocuments.slice(0, 4);
  // Reserve the catalogue and the highest-ranked independent source before filling with exact major matches.
  const curriculum = commonDocuments.find(({ id }) => id === "curriculum");
  const otherCommons = commonDocuments.filter(({ id }) => id !== "curriculum");
  const selected = [...(curriculum ? [curriculum] : []), ...otherCommons.slice(0, 1)];
  return [...selected, ...majorDocuments.slice(0, 4 - selected.length), ...otherCommons.slice(1)].slice(0, 4);
}
