const tools = [
  {
    "type": "function",
    "function": {
      "name": "draw_circle",
      "description": "Draw a filled circle. Use the requested color as fill color. Supports x, y, radius, color, strokeColor, strokeWidth and gradientColors.",
      "parameters": {
        "type": "object",
        "properties": {
          "x": {"type": "number"},
          "y": {"type": "number"},
          "radius": {"type": "number"},
          "color": {"type": "string"},
          "strokeColor": {"type": "string"},
          "strokeWidth": {"type": "number"},
          "gradientColors": {"type": "array", "items": {"type": "string"}}
        }
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "draw_rectangle",
      "description": "Draw a filled rectangle/square. Supports coordinates, color, strokeColor, strokeWidth and gradientColors.",
      "parameters": {
        "type": "object",
        "properties": {
          "topLeftX": {"type": "number"},
          "topLeftY": {"type": "number"},
          "bottomRightX": {"type": "number"},
          "bottomRightY": {"type": "number"},
          "color": {"type": "string"},
          "strokeColor": {"type": "string"},
          "strokeWidth": {"type": "number"},
          "gradientColors": {"type": "array", "items": {"type": "string"}}
        }
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "draw_line",
      "description": "Draw a line. Supports startX, startY, endX, endY, color and strokeWidth.",
      "parameters": {
        "type": "object",
        "properties": {
          "startX": {"type": "number"},
          "startY": {"type": "number"},
          "endX": {"type": "number"},
          "endY": {"type": "number"},
          "color": {"type": "string"},
          "strokeWidth": {"type": "number"}
        }
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "draw_text",
      "description": "Draw text. Supports text, x, y, color, fontSize, fontWeight and fontStyle.",
      "parameters": {
        "type": "object",
        "properties": {
          "text": {"type": "string"},
          "x": {"type": "number"},
          "y": {"type": "number"},
          "color": {"type": "string"},
          "fontSize": {"type": "number"},
          "fontWeight": {"type": "string"},
          "fontStyle": {"type": "string"}
        }
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "modify_selected",
      "description": "Modify the selected object. Use it when the user has selected a shape and asks to change color, outline, size, position, font size, bold, italic or gradient.",
      "parameters": {
        "type": "object",
        "properties": {
          "color": {"type": "string"},
          "strokeColor": {"type": "string"},
          "strokeWidth": {"type": "number"},
          "scale": {"type": "number"},
          "x": {"type": "number"},
          "y": {"type": "number"},
          "fontSize": {"type": "number"},
          "fontWeight": {"type": "string"},
          "fontStyle": {"type": "string"},
          "gradientColors": {"type": "array", "items": {"type": "string"}}
        }
      }
    }
  },
  {
    "type": "function",
    "function": {
      "name": "delete_selected",
      "description": "Delete selected object.",
      "parameters": {"type": "object", "properties": {}}
    }
  },
  {
    "type": "function",
    "function": {
      "name": "select_last",
      "description": "Select the last drawn object.",
      "parameters": {"type": "object", "properties": {}}
    }
  }
];