import { ToolRoute, toolMetadata } from "@/components/tools/toolPages";
import { TOOLS } from "@/lib/tools/paths";

type Props = { params: Promise<{ tool: string }>; searchParams: Promise<{ city?: string }> };

export const dynamicParams = false;
export function generateStaticParams() {
  return TOOLS.map((tool) => ({ tool }));
}
export async function generateMetadata({ params, searchParams }: Props) {
  return toolMetadata((await params).tool, "gu", searchParams);
}
export default async function Page({ params, searchParams }: Props) {
  return <ToolRoute toolParam={(await params).tool} locale="gu" search={searchParams} />;
}
