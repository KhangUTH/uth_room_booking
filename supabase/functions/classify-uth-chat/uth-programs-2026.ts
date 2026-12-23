// Danh mục theo khóa của Phòng Đào tạo, đối chiếu ngày 01/12/2026.
export const catalogYear = 2026;
export const catalogSource = (year?: number) => ({
  title: `Danh mục ngành và chuyên ngành${year ? `, khóa ${year}` : ""} – Phòng Đào tạo UTH`,
  url: "https://daotao.ut.edu.vn/danh-sach-nganh-chuyen-nganh-dao-tao/",
});

const standardAndAdvanced: [string, string[]][] = [
  ["Mạng máy tính truyền thông dữ liệu",["Mạng máy tính và truyền thông dữ liệu","Kỹ thuật thiết kế vi mạch và AI"]],
  ["Công nghệ thông tin",["Công nghệ thông tin","Smart logistics","Khoa học dữ liệu và AI","Công nghệ ô tô số","Truyền thông số và Đổi mới sáng tạo"]],
  ["Khoa học dữ liệu",["Khoa học dữ liệu","Công nghệ Blockchain và AI"]],
  ["Hệ thống thông tin quản lý",["Hệ thống thông tin quản lý","Kinh tế số và Trí tuệ nhân tạo"]],
  ["Kỹ thuật cơ khí",["Cơ khí đường sắt tốc độ cao và đường sắt đô thị","Cơ khí tự động","Kỹ thuật cơ khí hàng không"]],
  ["Kỹ thuật tàu thủy",["Kỹ thuật tàu thủy, công trình nổi và quản lý hệ thống công nghiệp"]],
  ["Kỹ thuật ô tô",["Cơ khí ô tô","Cơ điện tử ô tô"]],
  ["Kỹ thuật điện",["Năng lượng tái tạo","Hệ thống điện giao thông","Điện công nghiệp"]],
  ["Kỹ thuật điện tử – viễn thông",["Kỹ thuật điện tử – viễn thông"]],
  ["Kỹ thuật điều khiển và tự động hóa",["Kỹ thuật điều khiển và tự động hóa","Hệ thống điều khiển thiết bị bay không người lái (UAS)","Kỹ thuật năng lượng gió và tự động hóa","Kỹ thuật điều khiển, thông tin tín hiệu đường sắt tốc độ cao và đường sắt đô thị"]],
  ["Kỹ thuật môi trường",["Kỹ thuật môi trường","Quản lý an toàn và môi trường","Logistics xanh và phát triển bền vững"]],
  ["Kỹ thuật xây dựng",["Thiết kế nội thất","Xây dựng dân dụng và công nghiệp","Kỹ thuật xây dựng dân dụng ứng dụng công nghệ số"]],
  ["Kỹ thuật xây dựng và công trình thủy",["Xây dựng và quản lý cảng – công trình giao thông thủy"]],
  ["Kỹ thuật xây dựng công trình giao thông",["Xây dựng cầu đường","Xây dựng đường bộ","Xây dựng công trình giao thông đô thị","Xây dựng đường sắt tốc độ cao và đường sắt đô thị"]],
  ["Kinh tế xây dựng",["Kinh tế xây dựng","Kinh tế và quản lý bất động sản"]],
  ["Quản lý xây dựng",["Quản lý xây dựng"]],
  ["Logistics và quản lý chuỗi cung ứng",["Logistics và quản lý chuỗi cung ứng"]],
  ["Khai thác vận tải",["Quản trị logistics và vận tải đa phương thức","Quản lý và kinh doanh vận tải","Khai thác đường sắt tốc độ cao và đường sắt đô thị"]],
  ["Kinh tế vận tải",["Kinh tế hàng không","Kinh tế hàng hải và đường thủy"]],
  ["Khoa học hàng hải",["Điều khiển và quản lý tàu biển","Quản lý hàng hải và đường thủy","Kỹ thuật điện, điện tử và điều khiển","Quản lý cảng và logistics","Cơ điện tử","Khai thác máy tàu thủy và quản lý kỹ thuật"]],
  ["Ngôn ngữ Anh",["Ngôn ngữ Anh"]],
  ["Công nghệ kỹ thuật giao thông",["Quy hoạch và quản lý giao thông","Logistics và hạ tầng giao thông"]],
  ["Công nghệ kỹ thuật cơ khí",["Công nghệ kỹ thuật cơ khí"]],
  ["Công nghệ kỹ thuật ô tô",["Công nghệ kỹ thuật ô tô"]],
  ["Công nghệ kỹ thuật điều khiển và tự động hóa",["Công nghệ kỹ thuật điều khiển và tự động hóa"]],
  ["Luật",["Luật và chính sách hàng hải"]],
  ["Quản trị kinh doanh",["Quản trị kinh doanh","Kinh tế biển","Quản lý và công nghệ UAV","Kinh tế không gian tầm thấp"]],
];

const english = new Map([
  ["Logistics và quản lý chuỗi cung ứng", "Logistics và quản lý chuỗi cung ứng"],
  ["Công nghệ thông tin", "Công nghệ thông tin"],
  ["Hệ thống thông tin quản lý", "Kinh tế số và Trí tuệ nhân tạo"],
  ["Ngôn ngữ Anh", "Tiếng Anh thương mại, logistics và vận tải quốc tế"],
]);

for (const name of english.keys()) {
  if (!standardAndAdvanced.some(([majorName]) => majorName === name)) {
    throw new Error(`English map key không khớp danh mục ngành: ${name}`);
  }
}

export type UthMajor = { name: string; specializations: string[]; englishSpecialization?: string };

export const uthMajors: UthMajor[] = standardAndAdvanced.map(([name, specializations]) => ({
  name,
  specializations,
  englishSpecialization: english.get(name),
}));

export const catalogTopics = {
  universityMajors: "all",
  universityEnglishMajors: "english",
  universityStandardAdvancedMajors: "standard_advanced",
} as const;

export type CatalogTopic = keyof typeof catalogTopics;

export function catalogAnswer(majors: UthMajor[], topic: CatalogTopic, list: boolean, year: number) {
  const scope = catalogTopics[topic];
  const selected = scope === "english"
    ? majors.filter(({ englishSpecialization }) => englishSpecialization)
    : scope === "standard_advanced"
    ? majors.filter(({ specializations }) => specializations.length > 0)
    : majors;
  const qualifier = scope === "english" ? " có chương trình hoàn toàn bằng tiếng Anh"
    : scope === "standard_advanced" ? " thuộc nhóm chương trình chuẩn và tiên tiến" : "";
  const heading = `UTH có ${selected.length} ngành đại học chính quy${qualifier} cho khóa ${year}`;
  const wording = list
    ? `${heading}:\n\n${selected.map(({ name }, index) => `${index + 1}. ${name}`).join("\n")}`
    : `${heading}.`;
  return { intent: "public_knowledge", wording, topic, catalogYear: year, sources: [catalogSource(year)] };
}

export function summarizeCatalog(
  majors: UthMajor[],
  year: number,
  scope: "count" | "list_all" | "english" | "search" = "count",
  matches: { name: string; specializations: string[]; englishSpecialization?: string }[] = [],
) {
  const englishMajors = majors.filter(({ englishSpecialization }) => englishSpecialization);
  const summary = `Danh mục của Phòng Đào tạo UTH có ${majors.length} ngành khác nhau cho khóa ${year}, ` +
  `gộp nhóm chuẩn/tiên tiến và nhóm hoàn toàn bằng tiếng Anh. ` +
  `Có ${englishMajors.length} ngành xuất hiện trong nhóm hoàn toàn bằng tiếng Anh; các ngành này đã được tính trong tổng. ` +
  "Số này là phạm vi danh mục theo khóa; không dùng làm số mã xét tuyển hoặc số ngành của mọi bậc học.";
  if (scope === "list_all") return `${summary} Danh sách ngành của khóa: ${majors.map(({ name }) => name).join("; ")}.`;
  if (scope === "english") return `${summary} Các ngành hoàn toàn bằng tiếng Anh: ${englishMajors.map(({ name, englishSpecialization }) => `Ngành ${name}, chuyên ngành ${englishSpecialization}`).join("; ")}.`;
  if (scope === "search" && matches.length > 0) {
    const selected = matches.map(({ name, specializations, englishSpecialization }) =>
      [`Ngành ${name}`, ...specializations.map((specialization) => `chuyên ngành ${specialization} (chuẩn/tiên tiến)`), ...(englishSpecialization ? [`chuyên ngành ${englishSpecialization} (hoàn toàn bằng tiếng Anh)`] : [])].join(" – "));
    return `${summary} Ngành/chuyên ngành khớp: ${selected.join("; ")}.`;
  }
  return summary;
}
