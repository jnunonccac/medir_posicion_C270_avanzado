function medir_posicion_C270_avanzado
% Detecta piezas de color y muestra su posición, color y forma en vivo.
% Coloca calibracion_C270.mat en la misma carpeta que este programa.
% Usa piezas planas de color, separadas y enteras, sobre el fondo blanco.

carpeta = fileparts(mfilename('fullpath'));
archivo = fullfile(carpeta, 'calibracion_C270.mat');
if ~isfile(archivo)
    error('Coloca calibracion_C270.mat junto a medir_posicion_C270_avanzado.m.');
end
datos = load(archivo, 'cameraParams');
intr = datos.cameraParams.Intrinsics;
if ~isequal(intr.ImageSize, [720 1280])
    error('Se necesita la calibración de la C270 a 1280 x 720.');
end

nombres = webcamlist;
indice = find(contains(string(nombres), 'C270', 'IgnoreCase', true), 1);
if isempty(indice)
    error('Conecta la C270 y comprueba que MATLAB la muestre en webcamlist.');
end
cam = webcam(indice);
cam.Resolution = '1280x720';
foto = snapshot(cam);
[alto, ancho, ~] = size(foto);
if ~isequal([alto ancho], intr.ImageSize)
    error('La imagen recibida no tiene la resolución de la calibración.');
end

fig = figure('Name', 'PDI - Medición de piezas con la C270', ...
    'NumberTitle', 'off', 'MenuBar', 'none', 'ToolBar', 'none', ...
    'Position', [35 60 1150 640]);
cerrar = onCleanup(@() cerrarVentana(fig)); %#ok<NASGU>
ejes = axes('Parent', fig, 'Position', [0.02 0.17 0.64 0.80]);
video = image(ejes, foto);
axis(ejes, 'image');
axis(ejes, 'off');
hold(ejes, 'on');
marcaPieza = plot(ejes, NaN, NaN, 'm+', 'MarkerSize', 18, 'LineWidth', 2);
etiquetas = gobjects(0, 1);
contador = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.68 0.85 0.30 0.065], 'FontSize', 14, ...
    'FontWeight', 'bold', 'HorizontalAlignment', 'left', ...
    'String', 'Objetos detectados');
tabla = uitable(fig, 'Units', 'normalized', ...
    'Position', [0.68 0.24 0.30 0.60], 'Data', cell(0, 5), ...
    'ColumnName', {'Pieza', 'X (mm)', 'Y (mm)', 'Color', 'Forma'}, ...
    'ColumnWidth', {42 60 60 66 100}, 'RowName', {}, 'FontSize', 10);
estado = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.03 0.026 0.73 0.115], 'FontSize', 12, ...
    'HorizontalAlignment', 'left', ...
    'String', 'Pon el ajedrez plano y pulsa Leer ajedrez.');
setappdata(fig, 'capturar', false);
boton = uicontrol(fig, 'Style', 'pushbutton', 'Units', 'normalized', ...
    'Position', [0.77 0.056 0.20 0.06], 'String', 'Leer ajedrez', ...
    'Callback', @(~, ~) setappdata(fig, 'capturar', true));
elemento = strel('disk', 2, 0);

paso = 1;
while isgraphics(fig)
    foto = snapshot(cam);
    set(video, 'CData', foto);

    if getappdata(fig, 'capturar')
        setappdata(fig, 'capturar', false);
        switch paso
            case 1
                [H, mensaje] = ajustarPlano(foto, intr);
                set(estado, 'String', mensaje);
                if ~isempty(H)
                    paso = 2;
                    set(boton, 'String', 'Elegir zona y origen');
                end
            case 2
                set(boton, 'Enable', 'off');
                set(estado, 'String', { ...
                    'Marca dos esquinas opuestas del área de medición.', ...
                    'En el tercer clic, marca el punto físico (0,0).'});
                axes(ejes);
                try
                    [u, v, tecla] = ginput(3);
                catch excepcion
                    if ~isgraphics(fig)
                        break
                    end
                    rethrow(excepcion);
                end
                if ~isgraphics(fig)
                    break
                end
                if numel(u) ~= 3 || any(tecla ~= 1) || ...
                        any(u < 1 | u > ancho | v < 1 | v > alto)
                    set(estado, 'String', 'Haz los tres clics dentro de la imagen.');
                    set(boton, 'Enable', 'on');
                    continue
                end
                x1 = round(min(u(1:2)));
                x2 = round(max(u(1:2)));
                y1 = round(min(v(1:2)));
                y2 = round(max(v(1:2)));
                if x2 - x1 < 20 || y2 - y1 < 20 || ...
                        u(3) <= x1 || u(3) >= x2 || v(3) <= y1 || v(3) >= y2
                    set(estado, 'String', 'Elige un área más amplia con el origen dentro.');
                    set(boton, 'Enable', 'on');
                    continue
                end
                origen = puntosEnPlano([u(3) v(3)], intr, H);
                rectangle('Parent', ejes, 'Position', [x1 y1 x2-x1 y2-y1], ...
                    'EdgeColor', 'c', 'LineWidth', 1.5);
                plot(ejes, u(3), v(3), 'c+', 'MarkerSize', 18, 'LineWidth', 2);
                set(boton, 'String', 'Midiendo');
                paso = 3;
        end
    end

    if paso == 3
        zona = foto(y1:y2, x1:x2, :);
        piezas = medirPiezas(zona, [x1-1, y1-1], intr, H, origen, elemento);
        n = numel(piezas);
        datosTabla = cell(n, 5);
        centros = [NaN NaN];
        if n > 0
            centros = vertcat(piezas.uv);
        end
        set(marcaPieza, 'XData', centros(:, 1), 'YData', centros(:, 2));
        delete(etiquetas);
        etiquetas = gobjects(n, 1);
        for k = 1:n
            xy = piezas(k).xy;
            datosTabla(k, :) = {k, sprintf('%+.1f', xy(1)), ...
                sprintf('%+.1f', xy(2)), piezas(k).color, piezas(k).forma};
            posEtiqueta = centros(k, :) + [34, -28];
            if posEtiqueta(1) > ancho - 20
                posEtiqueta(1) = centros(k, 1) - 34;
            end
            if posEtiqueta(2) < 20
                posEtiqueta(2) = centros(k, 2) + 28;
            end
            etiquetas(k) = text(ejes, posEtiqueta(1), posEtiqueta(2), ...
                sprintf('%d', k), 'Color', 'w', 'BackgroundColor', [0.15 0.15 0.15], ...
                'HorizontalAlignment', 'center', 'FontWeight', 'bold', ...
                'Margin', 2, 'Clipping', 'on');
        end
        set(tabla, 'Data', datosTabla);
        set(contador, 'String', sprintf('Objetos detectados: %d', n));
        set(estado, 'String', {'Coloca las piezas completas y separadas dentro del rectángulo.', ...
            'X aumenta a la derecha. Y aumenta hacia arriba.'});
    end
    drawnow limitrate
end
end

function [H, mensaje] = ajustarPlano(foto, intr)
H = [];
[uv, tam] = detectCheckerboardPoints(foto, 'PartialDetections', false);
if size(uv, 1) ~= 40 || ~isequal(sort(tam(:).'), [6 9])
    mensaje = 'El tablero debe mostrar sus 40 esquinas internas. Revisa el encuadre y vuelve a pulsar.';
    return
end
uv = double(undistortPoints(uv, intr));
xy = double(patternWorldPoints('checkerboard', tam, 25)); % mm por casilla
n = size(xy, 1);
unos = ones(n, 1);
ceros = zeros(n, 3);

% El tablero queda alineado con la hoja. X crece a la derecha y Y hacia arriba.
direcciones = [unos, xy] \ uv;
if abs(direcciones(3, 1)) > abs(direcciones(2, 1))
    xy = xy(:, [2 1]);
    direcciones = direcciones([1 3 2], :);
end
xy = xy .* [sign(direcciones(2, 1)), -sign(direcciones(3, 2))];
xy = xy - mean(xy, 1);

% Cap. 2, ecs. (67)-(70). Ajuste de los ocho coeficientes con h33 = 1.
A = [[xy, unos], ceros, -uv(:, 1).*xy; ...
      ceros, [xy, unos], -uv(:, 2).*xy];
if rank(A) < 8
    mensaje = 'El ajuste del plano falló. Vuelve a colocar el tablero y pulsa Leer ajedrez.';
    return
end
h = A \ [uv(:, 1); uv(:, 2)];
ajuste = [h(1:3).'; h(4:6).'; h(7:8).', 1];
proyeccion = ajuste * [xy, unos].';
estimados = (proyeccion(1:2, :) ./ proyeccion(3, :)).';
errorRms = sqrt(mean(sum((uv - estimados).^2, 2)));
if ~isfinite(errorRms) || errorRms > 3 || rcond(ajuste) < 1e-10
    mensaje = 'El ajuste del tablero falló. Revisa su encuadre y que esté plano.';
    return
end
H = ajuste;
mensaje = {sprintf('40 esquinas. Ajuste del plano: %.2f px RMS.', errorRms), ...
    'Retira el ajedrez y deja visible la hoja blanca con tu cruz.', ...
    'Pulsa Elegir zona y origen sin mover la cámara.'};
end

function xy = puntosEnPlano(uv, intr, H)
% Cap. 2, ejemplo 7. Inversión de la homografía y normalización.
ideal = double(undistortPoints(uv, intr));
p = H \ [ideal, ones(size(ideal, 1), 1)].';
xy = (p(1:2, :) ./ p(3, :)).';
end

function piezas = medirPiezas(zona, desplazamiento, intr, H, origen, elemento)
% Caps. 1 y 3. Segmentación HSV, cierre y componentes conectados.
[hsv, mascarilla, rgbCorregida, brilloBlanco] = segmentarColor(zona);
cerrada = imclose(mascarilla, elemento);
huecos = imfill(cerrada, 'holes') & ~cerrada;
mascara = cerrada | (huecos & ~bwareaopen(huecos, 64, 8));
regiones = bwconncomp(mascara, 8);
[alto, ancho] = size(mascara);
piezas = struct('uv', {}, 'xy', {}, 'color', {}, 'forma', {});
tono = hsv(:, :, 1);
saturacion = hsv(:, :, 2);
pixelesRGB = reshape(rgbCorregida, [], 3);

for k = 1:regiones.NumObjects
    indices = regiones.PixelIdxList{k};
    if numel(indices) < 180
        continue
    end
    [filas, columnas] = ind2sub([alto ancho], indices);
    if min(columnas) == 1 || max(columnas) == ancho || ...
            min(filas) == 1 || max(filas) == alto
        continue
    end
    muestras = indices(mascarilla(indices));
    if isempty(muestras)
        continue
    end

    % Cap. 1, ec. (7). El centroide es el promedio de los píxeles de la región.
    uv = [mean(columnas), mean(filas)] + desplazamiento;
    xy = puntosEnPlano(uv, intr, H) - origen;
    color = nombrarColor(tono(muestras), saturacion(muestras), ...
        pixelesRGB(muestras, :), brilloBlanco);
    forma = nombrarForma(filas, columnas, alto, desplazamiento, intr, H);
    piezas(end+1) = struct('uv', uv, 'xy', xy, 'color', color, 'forma', forma); %#ok<AGROW>
end

% La numeración corresponde al orden de izquierda a derecha del fotograma.
if ~isempty(piezas)
    [~, orden] = sortrows(vertcat(piezas.uv));
    piezas = piezas(orden);
end
end

function [hsv, mascara, corregida, brilloBlanco] = segmentarColor(zona)
% Se estima el blanco del fondo en el borde de la zona, en cada fotograma.
rgb = im2single(zona);
[alto, ancho, ~] = size(rgb);
margen = max(1, round(min(alto, ancho) * 0.05));
borde = [reshape(rgb(1:margen, :, :), [], 3); ...
         reshape(rgb(end-margen+1:end, :, :), [], 3); ...
         reshape(rgb(:, 1:margen, :), [], 3); ...
         reshape(rgb(:, end-margen+1:end, :), [], 3)];
valor = max(borde, [], 2);
saturacion = (valor - min(borde, [], 2)) ./ max(valor, eps('single'));
visibles = valor > 0.055;
blanco = single([1 1 1]);
if nnz(visibles) >= 30
    limiteFondo = min(0.62, median(saturacion(visibles)) + 0.08);
    fondo = visibles & saturacion <= limiteFondo;
    if nnz(fondo) >= 30
        claros = fondo & valor >= median(valor(fondo));
        blanco = median(borde(claros, :), 1);
    end
end

% Compensación del color del iluminante y umbral relativo al brillo del papel.
brilloBlanco = mean(blanco);
ganancia = brilloBlanco ./ max(blanco, 0.05);
corregida = min(rgb .* reshape(ganancia, 1, 1, 3), 1);
hsv = rgb2hsv(corregida);
mascara = hsv(:, :, 2) >= 0.23 & hsv(:, :, 3) >= max(0.045, 0.14 * brilloBlanco);
end

function color = nombrarColor(tono, saturacion, rgb, brilloBlanco)
% Tono dominante ponderado por saturación. El rojo cruza 0 grados.
limites = [0 15 44 69 163 195 253 290 335 360] / 360;
nombres = {'Rojo', 'Naranja', 'Amarillo', 'Verde', 'Celeste', ...
    'Azul', 'Violeta', 'Magenta'};
clases = discretize(double(tono), limites);
clases(clases == 9) = 1;
pesos = accumarray(clases(:), double(saturacion(:)), [8 1]);
[peso, clase] = max(pesos);
color = 'Mixto';
if peso >= 0.50 * sum(pesos)
    color = nombres{clase};
    if strcmp(color, 'Azul')
        % Distingue azules claros usando la luminancia relativa al papel.
        claridad = median(rgb * single([0.299; 0.587; 0.114])) / brilloBlanco;
        if claridad >= 0.52
            color = 'Celeste';
        end
    end
end
end

function forma = nombrarForma(filas, columnas, alto, desplazamiento, intr, H)
% Cap. 4, sec. 4.2.1. Forma, área, perímetro y circularidad de la región.
forma = 'Irregular';
izquierda = accumarray(filas, columnas, [alto 1], @min, 0);
derecha = accumarray(filas, columnas, [alto 1], @max, 0);
ocupadas = find(izquierda > 0);
borde = unique([izquierda(ocupadas), ocupadas; derecha(ocupadas), ocupadas], 'rows');
if size(borde, 1) < 3 || rank(borde - borde(1, :)) < 2
    return
end
[~, areaPixel] = convhull(borde);
if numel(filas) < 0.90 * areaPixel
    return
end

% La forma se analiza en milímetros, tras corregir perspectiva y distorsión.
bordePlano = puntosEnPlano(borde + desplazamiento, intr, H);
[envolvente, area] = convhull(bordePlano);
contorno = bordePlano(envolvente, :);
perimetro = sum(hypot(diff(contorno(:, 1)), diff(contorno(:, 2))));
circularidad = 4*pi*area / perimetro^2;
extension = max(max(contorno, [], 1) - min(contorno, [], 1));
vertices = simplificarContorno(contorno(1:end-1, :), max(0.3, 0.04 * extension));
n = size(vertices, 1);

if n == 3 && polyarea(vertices(:, 1), vertices(:, 2)) >= 0.84 * area
    forma = 'Triángulo';
elseif n == 4 && polyarea(vertices(:, 1), vertices(:, 2)) >= 0.88 * area
    lados = vertices([2:4, 1], :) - vertices;
    longitudes = hypot(lados(:, 1), lados(:, 2));
    unitarios = lados ./ longitudes;
    cosenos = sum(unitarios .* unitarios([4, 1:3], :), 2);
    forma = 'Cuadrilátero';
    if max(abs(cosenos)) <= 0.30
        forma = 'Rectángulo';
        if max(longitudes) / min(longitudes) <= 1.17
            forma = 'Cuadrado';
        end
    end
elseif n >= 5
    relacionEjes = ajustarElipse(contorno, extension);
    if relacionEjes >= 0.88 && circularidad >= 0.92
        forma = 'Círculo';
    elseif relacionEjes > 0
        forma = 'Óvalo';
    elseif n <= 8 && polyarea(vertices(:, 1), vertices(:, 2)) >= 0.92 * area
        nombres = {'Pentágono', 'Hexágono', 'Heptágono', 'Octágono'};
        forma = nombres{n-4};
    end
end
end

function vertices = simplificarContorno(vertices, tolerancia)
% Quita vértices casi alineados para conservar las esquinas dominantes.
while size(vertices, 1) > 3
    anterior = vertices([end, 1:end-1], :);
    siguiente = vertices([2:end, 1], :);
    base = siguiente - anterior;
    delta = vertices - anterior;
    distancias = abs(base(:, 1).*delta(:, 2) - base(:, 2).*delta(:, 1)) ...
        ./ max(hypot(base(:, 1), base(:, 2)), eps);
    [distancia, indice] = min(distancias);
    if distancia > tolerancia
        break
    end
    vertices(indice, :) = [];
end
end

function relacion = ajustarElipse(contorno, extension)
% Ajuste de una elipse sobre muestras a intervalos regulares del contorno.
relacion = 0;
s = [0; cumsum(hypot(diff(contorno(:, 1)), diff(contorno(:, 2))))];
[s, indices] = unique(s, 'stable');
muestras = interp1(s, contorno(indices, :), (0:63).' * s(end)/64);
muestras = (muestras - mean(muestras, 1)) / extension;
x = muestras(:, 1);
y = muestras(:, 2);
A = [x.^2, 2*x.*y, y.^2, x, y];
if rank(A) < 5
    return
end
coeficientes = A \ ones(size(x));
Q = [coeficientes(1), coeficientes(2); coeficientes(2), coeficientes(3)];
valores = eig(Q);
if min(valores) <= 0
    return
end
centro = -0.5 * (Q \ coeficientes(4:5));
delta = muestras - centro.';
radio = sqrt(sum((delta * Q) .* delta, 2) / (1 + centro.' * Q * centro));
if max(abs(radio - 1)) <= 0.048
    relacion = sqrt(min(valores) / max(valores));
end
end

function cerrarVentana(fig)
if isgraphics(fig)
    delete(fig);
end
end
