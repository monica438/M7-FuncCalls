// Eines/function calls disponibles per al xat IA.
// Versió: eina de dibuix assistida per IA basada en l'exemple 0700.
// Important per granite3.3:2b: noms i paràmetres simples, sense esquemes massa profunds.
const tools = [
  {
    "type": "function",
    "function": {
      "name": "draw_line",
      "description": "Dibuixa una línia. Les coordenades poden ser absolutes en px, percentatges amb unitat '%' o paraules com centre, meitat, esquerra, dreta, dalt, baix.",
      "parameters": {
        "type": "object",
        "properties": {
          "id": {"type": "string"},
          "x1": {"type": ["number", "string"]},
          "y1": {"type": ["number", "string"]},
          "x2": {"type": ["number", "string"]},
          "y2": {"type": ["number", "string"]},
          "strokeColor": {"type": "string"},
          "strokeWidth": {"type": "number"}
        },
        "required": ["x1", "y1", "x2", "y2"]
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "draw_rectangle",
      "description": "Dibuixa un quadre/rectangle amb contorn, emplenat opcional i gradient opcional.",
      "parameters": {
        "type": "object",
        "properties": {
          "id": {"type": "string"},
          "x": {"type": ["number", "string"]},
          "y": {"type": ["number", "string"]},
          "width": {"type": ["number", "string"]},
          "height": {"type": ["number", "string"]},
          "strokeColor": {"type": "string"},
          "strokeWidth": {"type": "number"},
          "fillColor": {"type": "string"},
          "gradientType": {"type": "string", "enum": ["none", "linear", "radial"]},
          "gradientFrom": {"type": "string"},
          "gradientTo": {"type": "string"}
        },
        "required": ["x", "y", "width", "height"]
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "draw_circle",
      "description": "Dibuixa un cercle amb contorn, emplenat opcional i gradient opcional.",
      "parameters": {
        "type": "object",
        "properties": {
          "id": {"type": "string"},
          "cx": {"type": ["number", "string"]},
          "cy": {"type": ["number", "string"]},
          "radius": {"type": ["number", "string"]},
          "strokeColor": {"type": "string"},
          "strokeWidth": {"type": "number"},
          "fillColor": {"type": "string"},
          "gradientType": {"type": "string", "enum": ["none", "linear", "radial"]},
          "gradientFrom": {"type": "string"},
          "gradientTo": {"type": "string"}
        },
        "required": ["cx", "cy", "radius"]
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "draw_text",
      "description": "Dibuixa text amb tipografia, mida i estil: normal, bold/negreta, italic/cursiva.",
      "parameters": {
        "type": "object",
        "properties": {
          "id": {"type": "string"},
          "text": {"type": "string"},
          "x": {"type": ["number", "string"]},
          "y": {"type": ["number", "string"]},
          "color": {"type": "string"},
          "fontSize": {"type": "number"},
          "fontFamily": {"type": "string"},
          "bold": {"type": "boolean"},
          "italic": {"type": "boolean"}
        },
        "required": ["text", "x", "y"]
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "select_shape",
      "description": "Selecciona una figura o text pel seu id.",
      "parameters": {
        "type": "object",
        "properties": {"id": {"type": "string"}},
        "required": ["id"]
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "delete_shape",
      "description": "Esborra una figura o text pel seu id. Si no s'indica id, esborra la figura seleccionada.",
      "parameters": {
        "type": "object",
        "properties": {"id": {"type": "string"}}
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "update_shape",
      "description": "Canvia propietats d'una figura: posició, mida, contorn, colors, gradient, text, tipografia o estil. Si no s'indica id, modifica la seleccionada.",
      "parameters": {
        "type": "object",
        "properties": {
          "id": {"type": "string"},
          "x": {"type": ["number", "string"]},
          "y": {"type": ["number", "string"]},
          "x1": {"type": ["number", "string"]},
          "y1": {"type": ["number", "string"]},
          "x2": {"type": ["number", "string"]},
          "y2": {"type": ["number", "string"]},
          "cx": {"type": ["number", "string"]},
          "cy": {"type": ["number", "string"]},
          "width": {"type": ["number", "string"]},
          "height": {"type": ["number", "string"]},
          "radius": {"type": ["number", "string"]},
          "strokeColor": {"type": "string"},
          "strokeWidth": {"type": "number"},
          "fillColor": {"type": "string"},
          "gradientType": {"type": "string"},
          "gradientFrom": {"type": "string"},
          "gradientTo": {"type": "string"},
          "text": {"type": "string"},
          "color": {"type": "string"},
          "fontSize": {"type": "number"},
          "fontFamily": {"type": "string"},
          "bold": {"type": "boolean"},
          "italic": {"type": "boolean"}
        }
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "clear_canvas",
      "description": "Esborra tot el dibuix.",
      "parameters": {"type": "object", "properties": {}}
    }
  },
  {
    "type": "function",
    "function": {
      "name": "list_shapes",
      "description": "Mostra la llista de figures/textos amb ids i propietats.",
      "parameters": {"type": "object", "properties": {}}
    }
  },
  {
    "type": "function",
    "function": {
      "name": "canvas_info",
      "description": "Mostra la mida disponible del dibuix i exemples de coordenades relatives: 50%, meitat, centre, diagonal.",
      "parameters": {"type": "object", "properties": {}}
    }
  }
];