globalThis.drawDiagram = async (source, dark) => {
  document.body.replaceChildren()
  const fill = dark ? "#263d37" : "#ecf4f1"
  const stroke = dark ? "#86b7a7" : "#689588"
  const text = dark ? "#ebf3f0" : "#203a32"
  const line = dark ? "#b3c0bd" : "#586864"
  mermaid.initialize({
    securityLevel: "strict", startOnLoad: false, suppressErrorRendering: true,
    secure: ["secure", "securityLevel", "startOnLoad", "suppressErrorRendering", "imageLabels", "maxTextSize", "maxEdges"],
    imageLabels: false, maxTextSize: 50000, maxEdges: 1000,
    fontFamily: '-apple-system, BlinkMacSystemFont, "Apple SD Gothic Neo", sans-serif',
    theme: dark ? "dark" : "default",
    themeVariables: {
      mainBkg: fill, actorBkg: fill, primaryColor: fill, primaryBorderColor: stroke,
      nodeBorder: stroke, actorBorder: stroke, lineColor: line, signalColor: line,
      primaryTextColor: text, nodeTextColor: text, actorTextColor: text, signalTextColor: text,
      textColor: text, strokeWidth: "1.4px", dropShadow: "none",
      bkgColorArray: dark
        ? [fill, "#283745", "#42392b", "#393345", "#443031", "#343e31"]
        : [fill, "#eaf0f6", "#f6f1e8", "#f1eef6", "#f7edec", "#eff3e9"],
      borderColorArray: dark
        ? [stroke, "#91adc5", "#c4aa82", "#b2a1c5", "#cd9895", "#a2b68f"]
        : [stroke, "#8199b0", "#b4986f", "#9687ac", "#b77f7b", "#87a06b"]
    }
  })
  let drawing
  try {
    drawing = await mermaid.render("folio", source)
  } catch (error) {
    return {error: error.limit ? "limit" : "syntax", line: error.line || 0, column: error.column || 0}
  }
  const template = document.createElement("template")
  template.innerHTML = drawing.svg
  const svg = template.content.firstElementChild
  if (!(svg instanceof SVGSVGElement)) return {error: "render"}
  svg.querySelectorAll("script,foreignObject,image,iframe,object,embed,animate,set").forEach(item => item.remove())
  for (const item of [svg, ...svg.querySelectorAll("*")]) {
    for (const attr of [...item.attributes]) {
      if (/^on/i.test(attr.localName) || (attr.localName === "href" && !attr.value.startsWith("#"))) {
        item.removeAttributeNode(attr)
      }
    }
  }
  const box = svg.viewBox.baseVal
  if (!(box.width > 0 && box.height > 0)) return {error: "render"}
  const scale = Math.min(1, 9000 / Math.max(box.width, box.height), Math.sqrt(16000000 / (box.width * box.height)))
  const width = Math.ceil(box.width * scale)
  const height = Math.ceil(box.height * scale)
  Object.assign(svg.style, {width: width + "px", height: height + "px", maxWidth: "none", display: "block"})
  document.body.replaceChildren(svg)
  await document.fonts.ready
  return {width, height}
}
