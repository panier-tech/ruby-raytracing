class Image
  Pixel = Struct.new(:r, :g, :b)

  attr_reader :width, :height

  def initialize(width, height, color: [255, 255, 255])
    @width = width
    @height = height

    @img = Array.new(height) do
      Array.new(width) { Pixel.new(*color) }
    end
  end

  def set_pixel(x, y, r, g, b)
    return unless 0 <= x && x < @width
    return unless 0 <= y && y < @height

    @img[y][x] = Pixel.new(r, g, b)
  end

  def clear(r, g, b)
    @img.each do |row|
      row.each do |pixel|
        pixel.r = r
        pixel.g = g
        pixel.b = b
      end
    end
  end

  def downsample(scale)
    new_width = @width / scale
    new_height = @height / scale

    result = Image.new(new_width, new_height)

    new_height.times do |y|
      new_width.times do |x|
        r = g = b = 0

        scale.times do |dy|
          scale.times do |dx|
            p = @img[y * scale + dy][x * scale + dx]

            r += p.r
            g += p.g
            b += p.b
          end
        end

        n = scale * scale
        result.set_pixel(x, y, r / n, g / n, b / n)
      end
    end

    result
  end

  def save(name)
    File.open(name, "wb") do |f|
      f.write("P6\n#{@width} #{@height}\n255\n")

      @img.each do |row|
        f.write(row.map { |p| [p.r, p.g, p.b].pack("C3") }.join)
      end
    end
  end
end


class Vector3
  attr_reader :x, :y, :z

  def initialize(x, y, z)
    @x = x
    @y = y
    @z = z
  end

  def +(v)
    Vector3.new(x + v.x, y + v.y, z + v.z)
  end

  def -(v)
    Vector3.new(x - v.x, y - v.y, z - v.z)
  end

  def *(s)
    Vector3.new(x * s, y * s, z * s)
  end

  def dot(v)
    x * v.x + y * v.y + z * v.z
  end

  def cross(v)
    Vector3.new(
      y * v.z - z * v.y,
      z * v.x - x * v.z,
      x * v.y - y * v.x
    )
  end

  def length
    Math.sqrt(dot(self))
  end

  def normalize
    self * (1.0 / length)
  end
end


class Ray
  attr_reader :origin, :direction

  def initialize(origin, direction)
    @origin = origin
    @direction = direction.normalize
  end

  def at(t)
    origin + direction * t
  end
end


class Triangle
  attr_reader :v0, :v1, :v2, :color

  EPSILON = 1e-8

  def initialize(v0, v1, v2, color)
    @v0 = v0
    @v1 = v1
    @v2 = v2
    @color = color
  end

  def intersect(ray)
    edge1 = v1 - v0
    edge2 = v2 - v0

    h = ray.direction.cross(edge2)
    a = edge1.dot(h)

    return nil if a.abs < EPSILON

    f = 1.0 / a

    s = ray.origin - v0
    u = f * s.dot(h)

    return nil if u < 0.0 || u > 1.0

    q = s.cross(edge1)
    v = f * ray.direction.dot(q)

    return nil if v < 0.0 || u + v > 1.0

    t = f * edge2.dot(q)

    return nil if t <= 0.001

    point = ray.at(t)
    normal = edge1.cross(edge2).normalize

    [t, point, normal]
  end
end


class Mesh
  attr_reader :triangles

  def initialize
    @triangles = []
  end

  def add_triangle(v0, v1, v2, color)
    @triangles << Triangle.new(v0, v1, v2, color)
  end

  def add_polygon(vertices, color)
    return if vertices.length < 3

    (1...vertices.length - 1).each do |i|
      add_triangle(
        vertices[0],
        vertices[i],
        vertices[i + 1],
        color
      )
    end
  end

  def intersect(ray)
    closest = Float::INFINITY
    hit = nil

    @triangles.each do |triangle|
      result = triangle.intersect(ray)
      next unless result

      t, point, normal = result

      if t < closest
        closest = t
        hit = [t, point, normal, triangle.color]
      end
    end

    hit
  end
end


class Camera
  def initialize(width, height,
                 position: Vector3.new(0, 0, 0),
                 target: Vector3.new(0, 0, -1),
                 up: Vector3.new(0, 1, 0),
                 fov: 60)

    @width = width
    @height = height

    @aspect = width.to_f / height
    @scale = Math.tan(fov * Math::PI / 360)

    @origin = position

    forward = (target - position).normalize
    right = forward.cross(up).normalize
    up = right.cross(forward).normalize

    @forward = forward
    @right = right
    @up = up
  end

  def ray(x, y)
    px = (2.0 * (x + 0.5) / @width - 1) * @aspect * @scale
    py = (1.0 - 2.0 * (y + 0.5) / @height) * @scale

    direction =
      @right * px +
      @up * py +
      @forward

    Ray.new(@origin, direction)
  end
end


class Renderer
  def initialize(image, camera, objects, light_position:)
    @image = image
    @camera = camera
    @objects = objects

    @light_position = light_position
  end

  def render
    @image.height.times do |y|
      @image.width.times do |x|
        ray = @camera.ray(x, y)

        closest = Float::INFINITY
        hit = nil

        @objects.each do |object|
          result = object.intersect(ray)
          next unless result

          t, point, normal, color = result

          if t < closest
            closest = t
            hit = [point, normal, color]
          end
        end

        next unless hit

        point, normal, color = hit

        light_direction = (point - @light_position) * -1
        light_direction = light_direction.normalize
        
        intensity = [normal.dot(light_direction), 0.0].max

        ambient = 0.75
        intensity = ambient + intensity * (1.0 - ambient)

        color = color.map do |c|
          (c * intensity).clamp(0, 255).to_i
        end

        @image.set_pixel(x, y, *color)
      end
    end
  end
end


def main
  width = 1600
  height = 1500
  scale = 4

  img = Image.new(width, height)

  camera = Camera.new(
    width,
    height,
    position: Vector3.new(4, 3, 2),
    target: Vector3.new(0, 0, -5),
    fov: 60
  )

  # 立方体
  cube = Mesh.new

  vertices = [
    Vector3.new(-1, -1, -1),
    Vector3.new( 1, -1, -1),
    Vector3.new( 1,  1, -1),
    Vector3.new(-1,  1, -1),

    Vector3.new(-1, -1,  1),
    Vector3.new( 1, -1,  1),
    Vector3.new( 1,  1,  1),
    Vector3.new(-1,  1,  1)
  ]

  vertices.map! do |v|
    v + Vector3.new(0, 0, -4)
  end

  faces = [
    [[0, 1, 2, 3], [255, 80, 80]],
    [[5, 4, 7, 6], [80, 255, 80]],
    [[4, 0, 3, 7], [80, 80, 255]],
    [[1, 5, 6, 2], [255, 255, 80]],
    [[3, 2, 6, 7], [255, 80, 255]],
    [[4, 5, 1, 0], [80, 255, 255]]
  ]

  faces.each do |indices, color|
    polygon = indices.map { |i| vertices[i] }
    cube.add_polygon(polygon, color)
  end

  # 正二十面体
  icosahedron = Mesh.new

  phi = (1.0 + Math.sqrt(5)) / 2
  s = 0.8

  ico_vertices = [
    [-1,  phi,  0],
    [ 1,  phi,  0],
    [-1, -phi,  0],
    [ 1, -phi,  0],

    [ 0, -1,  phi],
    [ 0,  1,  phi],
    [ 0, -1, -phi],
    [ 0,  1, -phi],

    [ phi,  0, -1],
    [ phi,  0,  1],
    [-phi,  0, -1],
    [-phi,  0,  1]
  ]

  ico_vertices.map! do |x, y, z|
    Vector3.new(x * s + 3, y * s, z * s - 4)
  end

  ico_faces = [
    [0, 11, 5],
    [0, 5, 1],
    [0, 1, 7],
    [0, 7, 10],
    [0, 10, 11],

    [1, 5, 9],
    [5, 11, 4],
    [11, 10, 2],
    [10, 7, 6],
    [7, 1, 8],

    [3, 9, 4],
    [3, 4, 2],
    [3, 2, 6],
    [3, 6, 8],
    [3, 8, 9],

    [4, 9, 5],
    [2, 4, 11],
    [6, 2, 10],
    [8, 6, 7],
    [9, 8, 1]
  ]

  ico_faces.each do |indices|
    polygon = indices.map { |i| ico_vertices[i] }
    icosahedron.add_polygon(polygon, [80, 160, 255])
  end

  objects = [cube, icosahedron]

  light_position = Vector3.new(2, 5, 1)

  renderer = Renderer.new(
    img,
    camera,
    objects,
    light_position: light_position
  )

  renderer.render

  img = img.downsample(scale)

  filename = "raytracing.ppm"
  img.save(filename)

  puts "#{filename} に画像を保存しました"
end


if __FILE__ == $0
  main
end

