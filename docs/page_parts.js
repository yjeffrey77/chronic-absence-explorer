////////////////////////////////////////////////////////////////////////////////
//
// [ PROJ ] < Chronic Absence Explorer >
// [ FILE ] < page_parts.js >
// [ AUTH ] < Jeffrey Yo >
// [ INIT ] < 12/23/26 >
//
////////////////////////////////////////////////////////////////////////////////

//Goal: This file builds the parts of the page that Observable doesn't include:
//the page tabs, the school search box, the sortable table and the street maps.

////////////////////////////////////////////////////////////////////////////////

//add an element with a class and text
function make(tag, className = "", text = "") {
  const el = document.createElement(tag);
  if (className) el.className = className;
  if (text) el.textContent = text;
  return el;
}

// -----------------------------------------------------------------------------
// Part 1 - Pages
// -----------------------------------------------------------------------------

//Show one page ("school", "map" or "method") and hide the others.
export function showPage(name) {
  document.querySelectorAll(".page").forEach(el => { el.hidden = el.id !== `page-${name}`; });
  document.querySelectorAll("[data-page]").forEach(el => {
    el.classList.toggle("active", el.dataset.page === name);
    el.setAttribute("aria-current", el.dataset.page === name ? "page" : "false");
  });
  window.scrollTo(0, 0);
}

export function setUpPages() {
  document.querySelectorAll("[data-page]").forEach(el => {
    el.addEventListener("click", () => showPage(el.dataset.page));
  });
  showPage("school");
}

//Change an input from code, as if the user had done it.
export function setInput(input, value) {
  input.value = value;
  input.dispatchEvent(new Event("input", { bubbles: true }));
}

// -----------------------------------------------------------------------------
// Part 2 - School Search
// -----------------------------------------------------------------------------

//A search box for one school. Type any part of a school, city or district. Its
//value is the position of the chosen school in `schools`.
export function schoolSearch(schools, first, label = "Find a school") {
  const MAX_SHOWN = 50;
  const names = schools.map(s => `${s.school} (${s.city}, ${s.district})`);
  const plain = names.map(n => n.toLowerCase());
  const form = make("div", "school-search");
  const caption = make("label", "", label);
  const box = make("input", "form-control");
  const list = make("div", "school-list");
  let value = first;
  let shown = [];
  let marked = 0;

  box.type = "text";
  box.id = "school-box";
  caption.htmlFor = box.id;
  box.autocomplete = "off";
  box.placeholder = "Type a school, city or district";
  box.setAttribute("role", "combobox");
  box.setAttribute("aria-controls", "school-list");
  list.id = "school-list";
  list.setAttribute("role", "listbox");
  list.hidden = true;
  form.append(caption, box, list);

  const close = () => {
    list.hidden = true;
    box.setAttribute("aria-expanded", "false");
    box.value = names[value];
  };
  const mark = k => {
    marked = Math.max(0, Math.min(k, shown.length - 1));
    [...list.children].forEach((el, j) => el.classList.toggle("marked", j === marked));
    list.children[marked]?.scrollIntoView({ block: "nearest" });
  };
  const choose = i => {
    value = i;
    close();
    form.dispatchEvent(new Event("input", { bubbles: true }));
  };
  const search = text => {
    const words = text.toLowerCase().split(/\s+/).filter(Boolean);
    shown = [];
    for (let i = 0; i < plain.length && shown.length < MAX_SHOWN; i++) {
      if (words.every(w => plain[i].includes(w))) shown.push(i);
    }
    list.replaceChildren(...shown.map(i => {
      const option = make("div", "school-option", names[i]);
      option.setAttribute("role", "option");
      //mousedown runs before the box loses focus
      option.addEventListener("mousedown", event => { event.preventDefault(); choose(i); box.blur(); });
      return option;
    }));
    if (shown.length === 0) list.append(make("div", "quiet school-none", "No schools found"));
    list.hidden = false;
    box.setAttribute("aria-expanded", "true");
    if (shown.length) mark(0);
  };

  box.addEventListener("focus", () => { box.select(); search(""); });
  box.addEventListener("blur", close);
  //the box's own typing should not count as choosing a school
  box.addEventListener("input", event => { event.stopPropagation(); search(box.value); });
  box.addEventListener("keydown", event => {
    if (event.key === "ArrowDown") { event.preventDefault(); mark(marked + 1); }
    if (event.key === "ArrowUp") { event.preventDefault(); mark(marked - 1); }
    if (event.key === "Enter" && shown.length) { event.preventDefault(); choose(shown[marked]); box.blur(); }
    if (event.key === "Escape") box.blur();
  });

  Object.defineProperty(form, "value", { get: () => value, set: i => { value = i; box.value = names[i]; } });
  box.value = names[value];
  return form;
}

// -----------------------------------------------------------------------------
// Part 3 - Sortable Table
// -----------------------------------------------------------------------------

//`columns` is a list of {name, value, show, number}: `value` is used to sort and
//`show` is the text in the cell. Click a column name to sort.
export function sortableTable(rows, columns, emptyText) {
  const wrap = make("div", "table-wrap");
  const table = make("table", "table table-sm table-hover match-table");
  const head = make("tr");
  const body = make("tbody");
  let sorted = null;
  let up = true;

  const draw = () => {
    const order = [...rows];
    if (sorted) {
      order.sort((a, b) => {
        const x = sorted.value(a);
        const y = sorted.value(b);
        if (x === null || y === null) return (x === null) - (y === null); //missing goes last
        return (typeof x === "string" ? x.localeCompare(y) : x - y) * (up ? 1 : -1);
      });
    }
    body.replaceChildren(...order.map(row => {
      const tr = make("tr");
      tr.append(...columns.map(c => make("td", c.number ? "number" : "", c.show ? c.show(row) : c.value(row))));
      return tr;
    }));
    if (rows.length === 0) {
      const cell = make("td", "quiet", emptyText);
      cell.colSpan = columns.length;
      const tr = make("tr");
      tr.append(cell);
      body.append(tr);
    }
  };

  columns.forEach(c => {
    const th = make("th", c.number ? "number" : "");
    const button = make("button", "sort", c.name);
    button.type = "button";
    button.addEventListener("click", () => {
      up = sorted === c ? !up : true;
      sorted = c;
      head.querySelectorAll("th").forEach(el => el.removeAttribute("aria-sort"));
      th.setAttribute("aria-sort", up ? "ascending" : "descending");
      draw();
    });
    th.append(button);
    head.append(th);
  });

  const thead = make("thead");
  thead.append(head);
  table.append(thead, body);
  wrap.append(table);
  draw();
  return wrap;
}

// -----------------------------------------------------------------------------
// Part 4 - Maps
// -----------------------------------------------------------------------------

//Light gray street map from OpenFreeMap. It is free and needs no key, but the
//credit line has to stay. It is drawn in the browser by MapLibre, so it stays
//sharp at any zoom. Parks and woods are hidden. If the map can't load, the county
//lines still show. The county lines are hidden up close, because they are
//simplified and drift from the streets.
function addStreets(map) {
  try {
    const streets = L.maplibreGL({ style: "https://tiles.openfreemap.org/styles/positron" }).addTo(map);
    const gl = streets.getMaplibreMap();
    gl.on("style.load", () => {
      ["park", "landcover_wood"].forEach(id => {
        if (gl.getLayer(id)) gl.setLayoutProperty(id, "visibility", "none");
      });
    });
  } catch (error) {
    console.warn(`The street map could not load: ${error.message}`);
  }
}

//Make a map with streets, county lines and a legend. Returns the element for the
//page, with `map`, `dots` (the layer for schools) and `view` (sets what the map
//shows, and waits until the map is on the screen).
export function schoolMap({ height, countyLines, legendTitle = "", legend }) {
  const el = make("div", "school-map");
  el.style.height = `${height}px`;

  const map = L.map(el, { preferCanvas: true, maxZoom: 18, zoomSnap: 1 }).setView([37.2, -119.4], 6);
  map.attributionControl.setPrefix('<a href="https://leafletjs.com">Leaflet</a>');
  const counties = L.polyline(countyLines, { color: "#a3a3a3", weight: 1, opacity: 1, interactive: false });
  const toggleCounties = () => (map.getZoom() <= 8 ? counties.addTo(map) : counties.remove());
  map.on("zoomend", toggleCounties);
  toggleCounties();
  const dots = L.layerGroup().addTo(map);

  const box = L.control({ position: "bottomleft" });
  box.onAdd = () => {
    const div = make("div", "map-legend");
    if (legendTitle) div.append(make("strong", "", legendTitle));
    legend.forEach(([label, color]) => {
      const row = make("div");
      const swatch = make("i");
      swatch.style.background = color;
      row.append(swatch, label);
      div.append(row);
    });
    return div;
  };
  box.addTo(map);

  //a map can't be measured until its page is open, so set the view then
  let pending = null;
  let streets = false;
  const refresh = () => {
    if (el.clientWidth === 0) return;
    map.invalidateSize({ animate: false });
    if (!streets) { streets = true; addStreets(map); }
    if (pending) { pending(map); pending = null; }
  };
  new ResizeObserver(refresh).observe(el);

  return Object.assign(el, { map, dots, view: action => { pending = action; refresh(); } });
}

export function schoolDot(school, { radius, color, label, weight = 1.5, opacity = 1 }) {
  return L.circleMarker([school.lat, school.lon], {
    radius, weight, color: "white", opacity: 1, fillColor: color, fillOpacity: opacity
  }).bindTooltip(label);
}

// -----------------------------------------------------------------------------
// Part 5 - Charts That Fit Their Space
// -----------------------------------------------------------------------------

//Redraw a chart whenever its space changes width.
export function fitChart(draw) {
  const el = make("div", "chart");
  let last = 0;
  new ResizeObserver(() => {
    const width = Math.floor(el.clientWidth);
    if (width === 0 || width === last) return;
    last = width;
    el.replaceChildren(draw(width));
  }).observe(el);
  return el;
}

// -----------------------------------------------------------------------------
// END SCRIPT
// -----------------------------------------------------------------------------
